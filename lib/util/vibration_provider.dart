import 'package:cardabase/feature/settings/get_it.dart';
import 'package:cardabase/feature/settings/model.dart';
import 'package:cardabase/util/platform_support.dart';
import 'package:haptic_feedback/haptic_feedback.dart';

class VibrationProvider {
  const VibrationProvider({
    required this.settingsBox,
  });

  final SettingsBox settingsBox;

  Future<bool> _shouldVibrate() async =>
      supportsHaptics &&
      settingsBox.value.vibrateOnDifferentActions &&
      await Haptics.canVibrate();

  Future<void> vibrateSelection() async {
    if (await _shouldVibrate()) {
      await Haptics.vibrate(HapticsType.selection);
    }
  }

  Future<void> vibrateError() async {
    if (await _shouldVibrate()) {
      await Haptics.vibrate(HapticsType.error);
    }
  }

  Future<void> vibrateSuccess() async {
    if (await _shouldVibrate()) {
      await Haptics.vibrate(HapticsType.success);
    }
  }

  Future<void> vibrateWarning() async {
    if (await _shouldVibrate()) {
      await Haptics.vibrate(HapticsType.warning);
    }
  }

  Future<void> vibrateHeavy() async {
    if (await _shouldVibrate()) {
      await Haptics.vibrate(HapticsType.heavy);
    }
  }

  Future<void> vibrateMedium() async {
    if (await _shouldVibrate()) {
      await Haptics.vibrate(HapticsType.medium);
    }
  }

  Future<void> vibrateLight() async {
    if (await _shouldVibrate()) {
      await Haptics.vibrate(HapticsType.light);
    }
  }

  Future<void> vibrateRigid() async {
    if (await _shouldVibrate()) {
      await Haptics.vibrate(HapticsType.rigid);
    }
  }

  Future<void> vibrateSoft() async {
    if (await _shouldVibrate()) {
      await Haptics.vibrate(HapticsType.soft);
    }
  }
}
