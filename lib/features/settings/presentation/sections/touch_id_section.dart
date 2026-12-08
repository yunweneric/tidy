import 'package:flutter/material.dart';
import 'package:tidy/core/design/design.dart';
import 'package:tidy/core/feedback/feedback.dart';
import 'package:tidy/core/widgets/widgets.dart';
import 'package:tidy/features/settings/data/touch_id_bridge.dart';
import 'package:tidy/features/settings/presentation/widgets/settings_controls.dart';

/// Touch ID for `sudo`: Mole's `touchid`, with its `--dry-run` as a preview.
class TouchIdSection extends StatefulWidget {
  const TouchIdSection({super.key});

  @override
  State<TouchIdSection> createState() => _TouchIdSectionState();
}

class _TouchIdSectionState extends State<TouchIdSection> {
  TouchIdStatus? _status;
  bool _loading = true;
  bool _working = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final status = await TouchIdBridge.status();
    if (!mounted) return;
    setState(() {
      _status = status;
      _loading = false;
    });
  }

  Future<void> _toggle(bool enable) async {
    setState(() => _working = true);
    final error = await TouchIdBridge.set(enabled: enable);
    if (!mounted) return;
    setState(() => _working = false);
    if (error == null) {
      context.toastSuccess(
        enable
            ? 'sudo now accepts your fingerprint. Open a new Terminal window '
                'to try it.'
            : 'sudo asks for your password again.',
        title: enable ? 'Touch ID for sudo is on' : 'Touch ID for sudo is off',
      );
    } else if (error.startsWith('Cancelled')) {
      context.toastInfo(error);
    } else {
      context.toastError(error, title: 'That did not go through');
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.only(top: AppSpacing.xxl),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    final status = _status;
    if (status == null || !status.supported) {
      return SettingsGroup(
        children: [
          SettingsLabel(
            title: 'Not available on this Mac',
            detail:
                status == null
                    ? 'Tidy could not read /etc/pam.d. Try again later.'
                    : 'Touch ID for sudo uses /etc/pam.d/sudo_local, which '
                        'macOS 14 Sonoma introduced.',
          ),
        ],
      );
    }

    final preview = status.enabled ? status.whenDisabled : status.whenEnabled;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsGroup(
          title: 'Terminal',
          children: [
            SettingsRow(
              title: 'Use Touch ID for sudo',
              detail:
                  status.hasTouchId
                      ? 'When a command asks for your administrator password, '
                          'macOS shows the Touch ID prompt instead. The password '
                          'still works if the sensor is unavailable.'
                      : 'No Touch ID sensor was found. With it on, sudo still '
                          'falls back to your password, so it is harmless — '
                          'but it only helps with a sensor or Magic Keyboard '
                          'with Touch ID.',
              control:
                  _working
                      ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                      : Switch(
                        key: const ValueKey('touchid-switch'),
                        value: status.enabled,
                        onChanged: _toggle,
                      ),
            ),
            SettingsLabel(
              title: status.enabled ? 'On' : 'Off',
              detail:
                  'Tidy adds or removes one line in ${status.path}, a file '
                  'that survives macOS updates. /etc/pam.d/sudo itself is '
                  'never touched. Changing it asks for your password once.',
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        SettingsGroup(
          title:
              status.enabled ? 'Turning it off writes' : 'Turning it on writes',
          children: [
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Container(
                key: const ValueKey('touchid-preview'),
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: colors.surfaceRaised,
                  borderRadius: AppRadii.mdAll,
                  border: Border.all(color: colors.border),
                ),
                child: SelectableText(preview ?? '', style: context.text.mono),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlineActionButton(
            key: const ValueKey('touchid-refresh'),
            label: 'Check again',
            icon: AppIcons.refresh,
            onPressed: _load,
          ),
        ),
      ],
    );
  }
}
