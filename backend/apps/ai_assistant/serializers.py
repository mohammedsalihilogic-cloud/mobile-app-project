from rest_framework import serializers


class ChatInputSerializer(serializers.Serializer):
    message = serializers.CharField(max_length=10000, allow_blank=False, trim_whitespace=True)
    conversation_id = serializers.UUIDField(required=False, allow_null=True)


class TextInputSerializer(serializers.Serializer):
    text = serializers.CharField(max_length=30000, allow_blank=False, trim_whitespace=True)


class ExtractInputSerializer(TextInputSerializer):
    entity = serializers.ChoiceField(choices=['customer'], default='customer')


class SummarizeInputSerializer(TextInputSerializer):
    kind = serializers.ChoiceField(choices=['summary', 'report'], default='summary')


class QueryInputSerializer(serializers.Serializer):
    question = serializers.CharField(max_length=4000, allow_blank=False, trim_whitespace=True)
