import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:record/record.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../data/recipe_draft.dart';
import '../../l10n/app_localizations.dart';
import '../language_names.dart';
import '../widgets/paper.dart';
import 'recording_store.dart';

/// Longest recording; it stops by itself here.
const maxVoiceRecording = Duration(minutes: 3);

/// Languages a recipe can be dictated in (the voice function knows these).
const voiceLanguages = ['it', 'en', 'es', 'fr'];

/// The recipe language to start on: the app's, or Italian if the voice
/// function doesn't know it.
String voiceLanguageFor(Locale locale) =>
    voiceLanguages.contains(locale.languageCode) ? locale.languageCode : 'it';

/// Records a spoken recipe and returns it as a draft for the editor, or null
/// when the user cancels. The audio stays in memory (on mobile a temporary
/// file, deleted as soon as it is read) and is discarded after the upload.
Future<RecipeDraft?> showVoiceRecipeSheet(BuildContext context) {
  return showModalBottomSheet<RecipeDraft>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (_) => const VoiceRecipeSheet(),
  );
}

enum _Phase { ready, recording, sending, failed }

/// Why a recording didn't become a recipe.
enum VoiceProblem {
  micBlocked,
  micFailed,
  signedOut,
  tooLong,
  noAudio,
  noSpeech,
  notARecipe,
  service,
  notSetUp,
  network,
  unknown;

  /// Sending the same recording again might work: after a fault on the way,
  /// or, when nothing (or no recipe) was understood, once the recipe's
  /// language has been changed (it may have been the wrong one).
  bool canResend({required bool languageChanged}) => switch (this) {
        service || network || unknown => true,
        noSpeech || notARecipe => languageChanged,
        _ => false,
      };
}

class VoiceRecipeSheet extends StatefulWidget {
  const VoiceRecipeSheet({super.key});

  @override
  State<VoiceRecipeSheet> createState() => _VoiceRecipeSheetState();
}

class _VoiceRecipeSheetState extends State<VoiceRecipeSheet> {
  final _recorder = AudioRecorder();
  final _clock = Stopwatch();
  Timer? _ticker;

  _Phase _phase = _Phase.ready;
  VoiceProblem? _problem;

  /// The language the recipe is spoken and written in; starts on the app's.
  String? _language;

  /// The language of the last upload, to offer a resend once it changes.
  String? _sentLanguage;

  /// The take in progress: a temporary file path (mobile) or '' (web).
  String? _takePath;

  /// The last recording, in memory only, kept for "Try again".
  Uint8List? _audio;
  String _audioName = 'recording.m4a';
  String _audioType = 'audio/mp4';

  /// Lets Cancel abort an upload; [_attempt] ignores stale answers.
  Completer<void>? _abort;
  int _attempt = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _language ??= voiceLanguageFor(Localizations.localeOf(context));
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _abortUpload();
    _audio = null;
    final path = _takePath;
    // Discards any take in progress (file or blob) and frees the microphone.
    unawaited(_recorder
        .cancel()
        .catchError((_) {})
        .whenComplete(() => discardRecording(path))
        .whenComplete(_recorder.dispose));
    super.dispose();
  }

  void _abortUpload() {
    final abort = _abort;
    if (abort != null && !abort.isCompleted) abort.complete();
    _abort = null;
  }

  void _fail(VoiceProblem problem) {
    _ticker?.cancel();
    _clock.stop();
    if (!mounted) return;
    setState(() {
      _phase = _Phase.failed;
      _problem = problem;
    });
  }

  /// Chooses a format the platform can record and Whisper can read.
  Future<(RecordConfig, String, String)> _pickFormat() async {
    const speech = RecordConfig(
      numChannels: 1,
      bitRate: 64000,
      sampleRate: 44100,
      echoCancel: true,
      noiseSuppress: true,
      autoGain: true,
    );
    if (kIsWeb) {
      // WAV works in every browser and every speech-to-text provider (webm is
      // not documented by DeepInfra). 3 minutes at 16 kHz mono is about 6 MB.
      if (await _recorder.isEncoderSupported(AudioEncoder.wav)) {
        return (speech.copyWith(encoder: AudioEncoder.wav, sampleRate: 16000), 'wav', 'audio/wav');
      }
      if (await _recorder.isEncoderSupported(AudioEncoder.aacLc)) {
        return (speech.copyWith(encoder: AudioEncoder.aacLc), 'm4a', 'audio/mp4');
      }
      return (speech.copyWith(encoder: AudioEncoder.opus), 'webm', 'audio/webm');
    }
    return (speech.copyWith(encoder: AudioEncoder.aacLc), 'm4a', 'audio/mp4');
  }

  Future<void> _start() async {
    setState(() {
      _problem = null;
      _audio = null;
    });
    try {
      if (!await _recorder.hasPermission()) return _fail(VoiceProblem.micBlocked);
      final (config, extension, type) = await _pickFormat();
      final path = await newRecordingPath(extension);
      await _recorder.start(config, path: path);
      _takePath = path;
      _audioName = 'recording.$extension';
      _audioType = type;
    } catch (e) {
      debugPrint('voice: could not start recording (${e.runtimeType})');
      return _fail(VoiceProblem.micFailed);
    }
    if (!mounted) return;
    _clock
      ..reset()
      ..start();
    _ticker = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (_clock.elapsed >= maxVoiceRecording) {
        _stop();
      } else {
        setState(() {});
      }
    });
    setState(() => _phase = _Phase.recording);
  }

  Future<void> _stop() async {
    if (_phase != _Phase.recording) return;
    _ticker?.cancel();
    _clock.stop();
    setState(() => _phase = _Phase.sending);
    try {
      final path = await _recorder.stop();
      _takePath = null;
      if (path == null || path.isEmpty) return _fail(VoiceProblem.noSpeech);
      final (bytes, type) = await takeRecording(path); // also deletes/releases it
      if (bytes.isEmpty) return _fail(VoiceProblem.noSpeech);
      _audio = bytes;
      if (type != null) _useBrowserType(type);
    } catch (e) {
      debugPrint('voice: could not finish recording (${e.runtimeType})');
      return _fail(VoiceProblem.micFailed);
    }
    await _send();
  }

  /// On web the browser decides the container; name the file to match.
  void _useBrowserType(String type) {
    final t = type.toLowerCase();
    final extension = t.contains('webm')
        ? 'webm'
        : t.contains('ogg') || t.contains('opus')
            ? 'ogg'
            : t.contains('mp4') || t.contains('aac')
                ? 'm4a'
                : t.contains('wav')
                    ? 'wav'
                    : null;
    if (extension == null) return;
    _audioName = 'recording.$extension';
    _audioType = type.split(';').first.trim();
  }

  Future<void> _send() async {
    final audio = _audio;
    if (audio == null) return;
    final attempt = ++_attempt;
    _sentLanguage = _language;
    _abortUpload();
    final abort = _abort = Completer<void>();
    setState(() {
      _phase = _Phase.sending;
      _problem = null;
    });
    try {
      final response = await Supabase.instance.client.functions.invoke(
        'voice-recipe',
        body: {'duration_ms': '${_clock.elapsedMilliseconds}', 'language': _language!},
        files: [
          http.MultipartFile.fromBytes(
            'audio',
            audio,
            filename: _audioName,
            contentType: http.MediaType.parse(_audioType),
          ),
        ],
        abortSignal: abort.future,
      );
      if (!mounted || attempt != _attempt) return;
      final data = response.data;
      if (data is! Map) return _fail(VoiceProblem.unknown);
      _audio = null;
      Navigator.of(context).pop(RecipeDraft.fromJson(Map<String, dynamic>.from(data)));
    } on http.RequestAbortedException {
      // Cancelled by the user: nothing to show.
    } on FunctionException catch (e) {
      if (attempt == _attempt) _fail(_problemFor(e));
    } catch (e) {
      debugPrint('voice: upload failed (${e.runtimeType})');
      if (attempt == _attempt) _fail(VoiceProblem.unknown);
    }
  }

  static VoiceProblem _problemFor(FunctionException e) {
    final details = e.details;
    final code = details is Map ? details['error'] : null;
    return switch (code) {
      'unauthorized' => VoiceProblem.signedOut,
      'too_large' => VoiceProblem.tooLong,
      'no_audio' => VoiceProblem.noAudio,
      'no_speech' => VoiceProblem.noSpeech,
      'not_a_recipe' => VoiceProblem.notARecipe,
      'missing_key' => VoiceProblem.notSetUp,
      'provider_error' => VoiceProblem.service,
      _ => switch (e.status) {
          0 => VoiceProblem.network,
          401 => VoiceProblem.signedOut,
          404 => VoiceProblem.notSetUp, // function not deployed
          413 => VoiceProblem.tooLong,
          _ => VoiceProblem.service,
        },
    };
  }

  String _message(AppLocalizations l, VoiceProblem p) => switch (p) {
        VoiceProblem.micBlocked => l.voiceErrMicBlocked,
        VoiceProblem.micFailed => l.voiceErrMicFailed,
        VoiceProblem.signedOut => l.voiceErrSignedOut,
        VoiceProblem.tooLong => l.voiceErrTooLong,
        VoiceProblem.noAudio => l.voiceErrNoAudio,
        VoiceProblem.noSpeech => l.voiceErrNoSpeech,
        VoiceProblem.notARecipe => l.voiceErrNotRecipe,
        VoiceProblem.service => l.voiceErrService,
        VoiceProblem.notSetUp => l.voiceErrNotSetUp,
        VoiceProblem.network => l.voiceErrNetwork,
        VoiceProblem.unknown => l.voiceErrUnknown,
      };

  static String _clockText(Duration d) => '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    // The language can change before recording and after a failure (so "Try
    // again" resends the same audio in another language), not in between.
    final canPickLanguage = _phase == _Phase.ready || _phase == _Phase.failed;
    final language = [
      SectionHeading(l.voiceLanguage),
      if (canPickLanguage)
        WordChoice<String>(
          options: [for (final code in voiceLanguages) (code, languageName(code))],
          selected: _language,
          onSelected: (code) => setState(() => _language = code),
        )
      else
        Text(languageName(_language!), style: theme.textTheme.bodyLarge),
      const SizedBox(height: 16),
    ];

    final body = switch (_phase) {
      _Phase.ready => [
          Text(l.voiceIntro, style: theme.textTheme.bodyLarge),
          const SizedBox(height: 16),
          ...language,
          const SizedBox(height: 8),
          _BigButton(icon: Icons.mic, label: l.voiceStart, color: scheme.primary, onPressed: _start),
          const SizedBox(height: 8),
          Center(child: Text(l.voiceLimit, style: theme.textTheme.bodySmall)),
        ],
      _Phase.recording => [
          ...language,
          _BigButton(icon: Icons.stop, label: l.voiceStop, color: scheme.error, onPressed: _stop),
          const SizedBox(height: 16),
          Semantics(
            label: l.voiceRecording,
            child: Text(
              l.voiceTimer(_clockText(_clock.elapsed), _clockText(maxVoiceRecording)),
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(height: 8),
          LinearProgressIndicator(
            value: _clock.elapsedMilliseconds / maxVoiceRecording.inMilliseconds,
          ),
          const SizedBox(height: 8),
          Center(child: Text(l.voiceLimit, style: theme.textTheme.bodySmall)),
        ],
      _Phase.sending => [
          ...language,
          const SizedBox(height: 8),
          const Center(child: CircularProgressIndicator()),
          const SizedBox(height: 16),
          Semantics(
            liveRegion: true,
            child: Text(l.voiceWorking, textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
          ),
        ],
      _Phase.failed => [
          ...language,
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.error_outline, color: scheme.error),
              const SizedBox(width: 12),
              Expanded(
                child: Semantics(
                  liveRegion: true,
                  child: Text(_message(l, _problem ?? VoiceProblem.unknown), style: theme.textTheme.bodyLarge),
                ),
              ),
            ],
          ),
        ],
    };

    final canResend =
        _audio != null && (_problem?.canResend(languageChanged: _language != _sentLanguage) ?? false);
    final actions = <Widget>[
      TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(l.cancel)),
      if (_phase == _Phase.recording)
        FilledButton.icon(onPressed: _stop, icon: const Icon(Icons.stop), label: Text(l.voiceStop)),
      if (_phase == _Phase.failed && canResend)
        OutlinedButton(onPressed: _start, child: Text(l.voiceRecordAgain)),
      if (_phase == _Phase.failed)
        FilledButton(
          onPressed: canResend ? _send : _start,
          child: Text(canResend || _problem == VoiceProblem.micBlocked ? l.voiceRetry : l.voiceRecordAgain),
        ),
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l.voiceTitle, style: theme.textTheme.titleLarge),
          const SizedBox(height: 12),
          ...body,
          const SizedBox(height: 24),
          _Note(icon: Icons.lock_outline, text: l.voicePrivacy),
          const SizedBox(height: 8),
          _Note(icon: Icons.edit_note, text: l.voiceReview),
          const SizedBox(height: 16),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            runSpacing: 8,
            children: actions,
          ),
        ],
      ),
    );
  }
}

/// The large round record / stop button.
class _BigButton extends StatelessWidget {
  const _BigButton({required this.icon, required this.label, required this.color, required this.onPressed});

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final onColor =
        ThemeData.estimateBrightnessForColor(color) == Brightness.dark ? Colors.white : Colors.black;
    return Column(
      children: [
        Semantics(
          button: true,
          label: label,
          excludeSemantics: true,
          child: SizedBox.square(
            dimension: 96,
            child: FilledButton(
              onPressed: onPressed,
              style: FilledButton.styleFrom(
                backgroundColor: color,
                foregroundColor: onColor,
                shape: const CircleBorder(),
                padding: EdgeInsets.zero,
              ),
              child: Icon(icon, size: 44),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(label, style: Theme.of(context).textTheme.titleMedium),
      ],
    );
  }
}

/// A small icon + sentence, for the privacy and review notes.
class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: theme.colorScheme.onSurfaceVariant),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: theme.textTheme.bodyMedium)),
      ],
    );
  }
}
