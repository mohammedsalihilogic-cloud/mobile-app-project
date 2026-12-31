import 'package:flutter_test/flutter_test.dart';
import 'package:ilogic_mobile_app/features/ai_workspace/voice_confirmation.dart';

void main() {
  test(
    'confirmation parser accepts clear yes/no and rejects unclear speech',
    () {
      expect(parseVoiceSaveAnswer('yes'), VoiceSaveAnswer.yes);
      expect(parseVoiceSaveAnswer('No, cancel'), VoiceSaveAnswer.no);
      expect(parseVoiceSaveAnswer('maybe yes, no'), VoiceSaveAnswer.unclear);
      expect(parseVoiceSaveAnswer('ஆம்'), VoiceSaveAnswer.yes);
      expect(parseVoiceSaveAnswer('aama'), VoiceSaveAnswer.yes);
      expect(parseVoiceSaveAnswer('இல்லை'), VoiceSaveAnswer.no);
      expect(parseVoiceSaveAnswer('vendam'), VoiceSaveAnswer.no);
      expect(parseVoiceSaveAnswer(''), VoiceSaveAnswer.unclear);
    },
  );
}
