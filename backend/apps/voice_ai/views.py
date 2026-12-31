from django.db import transaction
from django.utils import timezone
from rest_framework import status
from rest_framework.decorators import (
    api_view,
    parser_classes,
    permission_classes,
    throttle_classes,
)
from rest_framework.parsers import FormParser, MultiPartParser
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response

from api.serializers import CustomerSerializer
from services.ai_provider import AIProviderUnavailable
from services.grok_service import grok_service
from services.faster_whisper_service import (
    AudioProcessingError,
    VoiceAudioError,
    transcribe_audio,
)

from .models import VoiceActionDraft
from .name_matching import (
    build_voice_hotwords,
    find_uncertain_voice_name_matches,
    get_visible_voice_names,
)
from .permissions import IsVoiceAIStaffMember
from .serializers import (
    CommandInputSerializer,
    ConfirmInputSerializer,
    TranscribeInputSerializer,
)
from .throttles import VoiceAIUserThrottle


@api_view(['POST'])
@permission_classes([IsAuthenticated, IsVoiceAIStaffMember])
@throttle_classes([VoiceAIUserThrottle])
@parser_classes([MultiPartParser, FormParser])
def transcribe(request):
    serializer = TranscribeInputSerializer(data=request.data)
    if not serializer.is_valid():
        return Response(serializer.errors, status=status.HTTP_400_BAD_REQUEST)
    name_records = get_visible_voice_names(request.user)
    try:
        text = transcribe_audio(
            serializer.validated_data['file'],
            language=serializer.validated_data['language'],
            hotwords=build_voice_hotwords(name_records),
        )
    except VoiceAudioError as exc:
        return Response(
            {'detail': str(exc), 'code': 'invalid_audio'},
            status=status.HTTP_400_BAD_REQUEST,
        )
    except AIProviderUnavailable as exc:
        return Response(
            {'detail': str(exc), 'code': 'local_speech_unavailable'},
            status=status.HTTP_503_SERVICE_UNAVAILABLE,
        )
    except AudioProcessingError as exc:
        return Response(
            {'detail': str(exc), 'code': 'local_speech_processing_failed'},
            status=status.HTTP_422_UNPROCESSABLE_ENTITY,
        )
    return Response({
        'text': text,
        'name_matches': find_uncertain_voice_name_matches(text, name_records),
    })


def _customer_proposal(transcript, language):
    result = grok_service.extract_customer_info(transcript, language=language)
    if not result['ok']:
        return {
            'intent': 'customer_entry',
            'requires_confirmation': True,
            'proposed_action': {
                'operation': 'create_customer',
                'data': {},
            },
            'warning': 'The customer details could not be structured. Review and edit before confirming.',
        }
    return {
        'intent': 'customer_entry',
        'requires_confirmation': True,
        'proposed_action': {
            'operation': 'create_customer',
            'data': result['data'],
        },
    }


def _employee_search_proposal(transcript, is_superuser, language):
    role = 'superuser' if is_superuser else 'staff_manager'
    result = grok_service.natural_language_query(
        transcript,
        role,
        language=language,
    )
    return {
        'intent': 'employee_search',
        'requires_confirmation': False,
        'proposed_action': {
            'operation': 'query_employees',
            'plan': result.get('data') if result['ok'] else None,
            'raw_text': result.get('raw_text', ''),
        },
    }


@api_view(['POST'])
@permission_classes([IsAuthenticated, IsVoiceAIStaffMember])
@throttle_classes([VoiceAIUserThrottle])
def command(request):
    serializer = CommandInputSerializer(data=request.data)
    if not serializer.is_valid():
        return Response(serializer.errors, status=status.HTTP_400_BAD_REQUEST)
    transcript = serializer.validated_data['transcript']
    language = serializer.validated_data['language']

    try:
        classified = grok_service.classify_voice_intent(
            transcript,
            language=language,
        )
        if not classified['ok']:
            intent = 'ai_assistant_input'
        else:
            intent = classified['data']['intent']

        if intent == 'customer_entry':
            response_data = _customer_proposal(transcript, language)
        elif intent == 'employee_search':
            response_data = _employee_search_proposal(
                transcript,
                request.user.is_superuser,
                language,
            )
        elif intent == 'report_query':
            response_data = {
                'intent': 'report_query',
                'requires_confirmation': False,
                'proposed_action': {
                    'operation': 'generate_report',
                    'source_text': transcript,
                },
            }
        else:
            reply = grok_service.chat(
                transcript,
                language=language,
                reply_style='tanglish' if language == 'ta' else None,
            )
            response_data = {
                'intent': 'ai_assistant_input',
                'requires_confirmation': False,
                'proposed_action': {
                    'operation': 'assistant_reply',
                    'reply': reply['reply'],
                },
            }
    except AIProviderUnavailable:
        return Response(
            {
                'detail': 'Local AI is unavailable. Start Ollama and verify the configured model.',
                'code': 'ai_provider_unavailable',
            },
            status=status.HTTP_503_SERVICE_UNAVAILABLE,
        )

    response_data['transcript'] = transcript
    if response_data['requires_confirmation']:
        draft = VoiceActionDraft.objects.create(
            user=request.user,
            intent=response_data['intent'],
            transcript=transcript,
            proposed_action=response_data['proposed_action'],
        )
        response_data['draft_id'] = str(draft.draft_id)
    return Response(response_data)


@api_view(['POST'])
@permission_classes([IsAuthenticated, IsVoiceAIStaffMember])
@throttle_classes([VoiceAIUserThrottle])
def confirm(request):
    serializer = ConfirmInputSerializer(data=request.data)
    if not serializer.is_valid():
        return Response(serializer.errors, status=status.HTTP_400_BAD_REQUEST)
    data = serializer.validated_data

    with transaction.atomic():
        draft = VoiceActionDraft.objects.select_for_update().filter(
            draft_id=data['draft_id'],
            user=request.user,
        ).first()
        if draft is None:
            return Response(
                {'detail': 'Voice action draft was not found.', 'code': 'draft_not_found'},
                status=status.HTTP_404_NOT_FOUND,
            )
        if draft.status != VoiceActionDraft.STATUS_PENDING:
            return Response(
                {'detail': 'Only a pending draft can be confirmed.', 'code': 'draft_not_pending'},
                status=status.HTTP_409_CONFLICT,
            )
        if draft.intent != 'customer_entry':
            return Response(
                {'detail': 'Only customer-entry drafts require this confirmation endpoint.',
                 'code': 'confirmation_not_required'},
                status=status.HTTP_400_BAD_REQUEST,
            )

        record_serializer = CustomerSerializer(data=data['reviewed_data'])
        if not record_serializer.is_valid():
            return Response(record_serializer.errors, status=status.HTTP_400_BAD_REQUEST)
        record = record_serializer.save()
        draft.status = VoiceActionDraft.STATUS_CONFIRMED
        draft.confirmed_at = timezone.now()
        draft.proposed_action = {
            'operation': 'create_customer',
            'data': data['reviewed_data'],
        }
        draft.save(update_fields=[
            'status', 'confirmed_at', 'proposed_action', 'updated_at',
        ])

    return Response({
        'status': 'confirmed',
        'intent': draft.intent,
        'record_type': 'customer',
        'record_id': record.pk,
    }, status=status.HTTP_201_CREATED)
