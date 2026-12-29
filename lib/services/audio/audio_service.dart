/// Audio playback, TTS and offline caching.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:audioplayers/audioplayers.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_tts/flutter_tts.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../../models/sentence.dart';
import '../http/lesson_media_client.dart';
import '../http/lesson_media_url.dart';
import 'tts_text.dart';
import 'tts_voice.dart';
import '../yaml_parser_service.dart';

class AudioService extends ChangeNotifier {
  final AudioPlayer _player;
  final FlutterTts _tts;
  final bool _offlineTts;
  final Random _random;
  Directory? _cacheDir;

  /// The folder a test keeps the cache in, instead of the app's own.
  final Directory? _givenCacheDir;

  bool _isPlaying = false;
  String? _currentlyPlayingKey;
  bool _isSpeakingWithNativeTts = false;
  StreamSubscription? _completeSub;
  Completer<void>? _activePlaybackCompleter;
  bool _isDisposed = false;

  /// Bumped by every [stop] and by every new playback. An async playback (a
  /// single clip, a TTS utterance or a whole answer sequence) remembers the
  /// value it started under and gives up as soon as it no longer matches, so a
  /// stopped or superseded playback can neither start its next clip nor
  /// overwrite the state of the playback that replaced it.
  int _generation = 0;

  bool get isPlaying => _isPlaying;
  String? get currentlyPlayingKey => _currentlyPlayingKey;

  /// Whether text-to-speech uses the device's own voices: Android's TTS
  /// engine, or on the web the browser's (Web Speech). Elsewhere it streams
  /// an online voice.
  bool get usesOfflineTts => _offlineTts;

  TtsVoiceUsed? _lastVoice;

  /// The voice the last offline TTS utterance was spoken with, or tried to
  /// be, so an editor can say when a locale prefix found no voice of its own.
  TtsVoiceUsed? get lastVoice => _lastVoice;

  Future<TtsVoiceList>? _voiceList;
  AppLifecycleListener? _voiceListLifecycle;

  /// Every voice of the device's current TTS engine, for showing which
  /// locales can be used in a `tts` prefix. Only offline TTS (Android) has a
  /// voice list; elsewhere this is empty.
  ///
  /// Asking the engine takes a while, so the list is kept until the app is
  /// resumed (voices may have been installed in the meantime).
  Future<TtsVoiceList> listVoices() {
    if (!usesOfflineTts) return Future.value(const TtsVoiceList(null, []));
    _voiceListLifecycle ??= AppLifecycleListener(
      onResume: () => _voiceList = null,
    );
    return _voiceList ??= _loadVoices().then((list) {
      // An engine that failed to answer is asked again next time.
      if (list.voices.isEmpty) _voiceList = null;
      return list;
    });
  }

  /// Starts [listVoices] in the background, so the list is ready when it is
  /// shown.
  void warmVoices() {
    if (usesOfflineTts) unawaited(listVoices());
  }

  Future<TtsVoiceList> _loadVoices() async {
    String? engine;
    var voices = <TtsVoice>[];
    try {
      // A browser has no engines to name (the web plugin cannot answer).
      if (!kIsWeb) {
        final defaultEngine = await _tts.getDefaultEngine;
        engine = defaultEngine?.toString();
      }
      voices = TtsVoice.fromPlugin(await _tts.getVoices);
      // Only offline voices need their language data on the device. The
      // checks are sent together rather than one round trip at a time.
      final locales = {
        for (final voice in voices)
          if (voice.offline) voice.locale,
      }.toList();
      final answers = await Future.wait(locales.map(_tts.isLanguageInstalled));
      final installed = {
        for (var i = 0; i < locales.length; i++) locales[i]: answers[i] == true,
      };
      voices = [
        for (final voice in voices)
          voice.offline
              ? voice.withInstalled(installed[voice.locale] ?? false)
              : voice,
      ];
    } catch (e) {
      debugPrint('Could not list TTS voices: $e');
    }
    voices.sort((a, b) {
      final byLocale = a.locale.compareTo(b.locale);
      return byLocale != 0 ? byLocale : a.name.compareTo(b.name);
    });
    return TtsVoiceList(engine, voices);
  }

  AudioService() : this.withPlayers();

  /// Lets tests supply fake players, force the offline-TTS code path on a
  /// non-Android host, and keep the cache in a folder of their own: on Windows
  /// it is otherwise the app's real one, whatever path_provider says.
  @visibleForTesting
  AudioService.withPlayers({
    AudioPlayer? player,
    FlutterTts? tts,
    bool? offlineTts,
    Random? random,
    Directory? cacheDirectory,
  }) : _player = player ?? AudioPlayer(),
       _random = random ?? Random(),
       _tts = tts ?? FlutterTts(),
       _offlineTts = offlineTts ?? (kIsWeb || Platform.isAndroid),
       _givenCacheDir = cacheDirectory {
    _initCacheDir();
    _completeSub = _player.onPlayerComplete.listen((_) {
      _isPlaying = false;
      _currentlyPlayingKey = null;
      if (!_isDisposed) notifyListeners();
      if (_activePlaybackCompleter != null &&
          !_activePlaybackCompleter!.isCompleted) {
        _activePlaybackCompleter!.complete();
      }
      // The player's errors come here too. [_playAudio] gets the same one
      // from play(), and handles it; unheard here, it would be uncaught.
    }, onError: (Object e) => debugPrint('Audio player error: $e'));

    _player.onPlayerStateChanged.listen((state) {
      final playing = state == PlayerState.playing;
      if (playing != _isPlaying) {
        _isPlaying = playing;
        if (!_isDisposed) notifyListeners();
      }
    });
  }

  Future<void> _initCacheDir() async {
    // The web has no files: the browser's own HTTP cache keeps audio.
    if (kIsWeb) return;
    try {
      if (_givenCacheDir case final given?) {
        _cacheDir = given;
        await given.create(recursive: true);
        return;
      }
      Directory baseDir;
      try {
        baseDir = await getApplicationCacheDirectory();
      } catch (_) {
        baseDir = await getApplicationSupportDirectory();
      }

      final targetDir = Platform.isWindows
          ? Directory(
              '${Platform.environment['LOCALAPPDATA'] ?? baseDir.path}${Platform.pathSeparator}cc.polv${Platform.pathSeparator}lingua.srs${Platform.pathSeparator}audio_cache',
            )
          : Directory('${baseDir.path}${Platform.pathSeparator}audio_cache');

      _cacheDir = targetDir;
      if (!await _cacheDir!.exists()) {
        await _cacheDir!.create(recursive: true);
      }

      await _migrateLegacyCacheIfNeeded();
    } catch (e) {
      debugPrint('Error initializing audio sandbox cache directory: $e');
    }
  }

  Future<void> _migrateLegacyCacheIfNeeded() async {
    if (_cacheDir == null || !Platform.isWindows) return;

    final legacyDir = Directory(
      '${Platform.environment['APPDATA'] ?? ''}${Platform.pathSeparator}com.example${Platform.pathSeparator}lingua_srs${Platform.pathSeparator}audio_cache',
    );
    if (!await legacyDir.exists()) return;

    final cachedEntities = await _cacheDir!.list().toList();
    if (cachedEntities.any((entity) => entity is File || entity is Directory)) {
      return;
    }

    await _copyCacheTree(legacyDir, _cacheDir!);
  }

  Future<void> _copyCacheTree(Directory sourceDir, Directory targetDir) async {
    await for (final entity in sourceDir.list(
      recursive: false,
      followLinks: false,
    )) {
      final fileName = entity.path.split(Platform.pathSeparator).last;
      final destinationPath =
          '${targetDir.path}${Platform.pathSeparator}$fileName';

      if (entity is File) {
        final destination = File(destinationPath);
        if (!await destination.exists()) {
          await entity.copy(destination.path);
        }
      } else if (entity is Directory) {
        final childTarget = Directory(destinationPath);
        if (!await childTarget.exists()) {
          await childTarget.create(recursive: true);
        }
        await _copyCacheTree(entity, childTarget);
      }
    }
  }

  String _getCacheFilePath(String url) {
    final hash = md5.convert(utf8.encode(url)).toString();
    return '${_cacheDir!.path}/$hash.mp3';
  }

  /// Downloads [url], over HTTPS ([openLessonMedia]), to [targetPath].
  Future<void> _downloadAndCache(String url, String targetPath) async {
    try {
      final (_, saved) = await _startDownload(url, targetPath);
      await saved;
    } catch (e) {
      debugPrint('Background download failed for $url: $e');
    }
  }

  /// Starts downloading [url] to [targetPath]. Completes once the server
  /// answers, with the address its redirects end at, and whether the file is
  /// saved, which is known later and never fails.
  Future<(Uri, Future<bool>)> _startDownload(
    String url,
    String targetPath,
  ) async {
    final client = http.Client();
    try {
      final (response, uri) = await openLessonMedia(
        client,
        url,
      ).timeout(_downloadTimeout);
      final saved = _save(response, targetPath).whenComplete(client.close);
      return (uri, saved);
    } catch (_) {
      client.close();
      rethrow;
    }
  }

  Future<bool> _save(http.StreamedResponse answer, String targetPath) async {
    try {
      final response = await http.Response.fromStream(answer)
          .timeout(_downloadTimeout);
      if (response.statusCode != 200 || response.bodyBytes.length <= 200) {
        return false;
      }
      final tempFile = File('$targetPath.tmp');
      await tempFile.writeAsBytes(response.bodyBytes);
      await tempFile.rename(targetPath);
      debugPrint('Successfully cached audio to: $targetPath');
      return true;
    } catch (e) {
      debugPrint('Could not save audio to $targetPath: $e');
      return false;
    }
  }

  static const _downloadTimeout = Duration(seconds: 15);

  /// How long a recording's first play waits for the whole file once its
  /// server answers. A longer one is streamed, which asks the server again.
  static const _streamAfter = Duration(seconds: 2);

  /// What to play for the recording at [url], which isn't saved yet: the
  /// file, downloaded to [cachePath]. Asking the server only once matters
  /// when it takes seconds to answer (#643). A long recording is streamed
  /// while it downloads, from where its redirects end: the player would
  /// follow them itself, to `http://` too. A browser refuses those on its
  /// own.
  Future<Source> _firstPlay(String url, String? cachePath) async {
    if (kIsWeb) return UrlSource(lessonMediaUrl(url));
    if (cachePath == null) return UrlSource(await _streamUrl(url));
    final (uri, saved) = await _startDownload(url, cachePath);
    final ready = await saved.timeout(_streamAfter, onTimeout: () => false);
    return ready ? DeviceFileSource(cachePath) : UrlSource('$uri');
  }

  /// The address to stream the recording at [url] from, where it can't be
  /// saved.
  Future<String> _streamUrl(String url) async {
    final client = http.Client();
    try {
      return await resolveLessonMedia(client, url).timeout(_downloadTimeout);
    } finally {
      client.close();
    }
  }

  /// Pre-fetches a list of audio or TTS URLs in background so they are ready for instant offline play
  void prefetchAudios(List<String?> urls) {
    if (_cacheDir == null) return;
    for (final url in urls) {
      if (url == null || url.trim().isEmpty) continue;
      final trimmed = url.trim();
      if (!trimmed.startsWith('http://') && !trimmed.startsWith('https://')) {
        continue;
      }

      unawaited(_prefetchAudio(trimmed));
    }
  }

  /// Downloads [url] into the cache unless it is there already. The file is
  /// checked without blocking: a review starts by prefetching, in the frame
  /// that shows it (#403).
  Future<void> _prefetchAudio(String url) async {
    final cachePath = _getCacheFilePath(url);
    final file = File(cachePath);
    try {
      if (await file.exists() && await file.length() >= 200) return;
    } on FileSystemException {
      // Downloaded again, as for a missing file.
    }
    await _downloadAndCache(url, cachePath);
  }

  /// The language code for the online TTS service. Chinese keeps its region
  /// (`zh-TW` for Taiwan and traditional script, else `zh-CN`); other
  /// languages are reduced to the language alone. With no [lang], the one
  /// the script of [text] shows ([YamlParserService.scriptLanguage]), else
  /// null: there is no fixed language to fall back on (#296).
  static String? _resolveLanguageCode(String? lang, String text) {
    if (lang == null || lang.trim().isEmpty) {
      final guessed = YamlParserService.scriptLanguage([text]);
      return guessed == null ? null : _resolveLanguageCode(guessed, text);
    }
    final lower = lang.toLowerCase().trim();
    final parts = lower.split(RegExp('[-_]'));
    if (parts.first == 'zh' || parts.first == 'chinese') {
      // Hong Kong and Macau speak Cantonese, not Taiwan's Mandarin.
      if (TtsVoice.languageOf(lower) == 'yue') return 'yue';
      const traditional = {'tw', 'hant'};
      return parts.skip(1).any(traditional.contains) ? 'zh-TW' : 'zh-CN';
    }
    if (lower == 'ko' || lower == 'korean') return 'ko';
    if (lower == 'ja' || lower == 'japanese') return 'ja';
    if (lower == 'es' || lower == 'spanish') return 'es';
    if (lower == 'fr' || lower == 'french') return 'fr';
    if (lower == 'de' || lower == 'german') return 'de';
    if (lower == 'en' || lower == 'english') return 'en';
    return parts.first;
  }

  /// Generates an audio stream URL for TTS. A locale prefix on [text]
  /// (`zh-TW:垃圾`, see [TtsText]) picks the voice instead of [language].
  /// Null when neither they nor the script of the text give a language.
  String? getTtsUrl(String text, {String? language}) {
    final tts = TtsText.parse(text);
    return _ttsUrl(
      Sentence.cleanForSpeech(tts.text),
      language: tts.locale ?? language,
    );
  }

  String? _ttsUrl(String clean, {String? language}) {
    final lang = _resolveLanguageCode(language, clean);
    if (lang == null) return null;
    final encoded = Uri.encodeComponent(clean);
    return 'https://translate.google.com/translate_tts?ie=UTF-8&tl=$lang&client=tw-ob&q=$encoded';
  }

  bool _isCurrent(int session) => !_isDisposed && session == _generation;

  /// Uses an installed Android voice, or a browser voice on the web; other
  /// platforms stream and cache online TTS.
  ///
  /// A locale prefix on [text] (`zh-TW:垃圾`, see [TtsText]) is not spoken:
  /// it picks the voice instead of [language].
  Future<void> speak(String text, {String? language}) async {
    if (Sentence.cleanForSpeech(TtsText.parse(text).text).isEmpty) return;
    await _speak(text, ++_generation, language: language);
  }

  Future<void> _speak(String text, int session, {String? language}) async {
    final tts = TtsText.parse(text);
    final clean = Sentence.cleanForSpeech(tts.text);
    if (clean.isEmpty) return;
    final voice = tts.locale ?? language;

    if (usesOfflineTts) {
      await _haltPlayback();
      if (!_isCurrent(session)) return;
      await _speakWithOfflineAndroidTts(clean, text, session, language: voice);
      return;
    }

    final ttsUrl = _ttsUrl(clean, language: voice);
    if (ttsUrl == null) {
      debugPrint('Not spoken: no language is known for "$clean".');
      return;
    }
    await _playAudio(
      ttsUrl,
      session,
      playingKey: 'tts_${text.trim()}',
      isTts: true,
    );
  }

  Future<void> _speakWithOfflineAndroidTts(
    String cleanText,
    String originalText,
    int session, {
    String? language,
  }) async {
    try {
      // A region given with the language (a `ko-KR:` prefix) is kept, so its
      // voices are preferred; otherwise the language is resolved as for
      // online TTS, which turns plain `zh` into `zh-CN`.
      final requested = language != null && TtsVoice.regionOf(language) != null
          ? language
          : _resolveLanguageCode(language, cleanText);
      if (requested == null) {
        _lastVoice = null;
        debugPrint('Not spoken: no language is known for "$cleanText".');
        return;
      }
      final requestedLanguage = TtsVoice.languageOf(requested);
      final requestedRegion = TtsVoice.regionOf(requested);
      final availableVoices = await _tts.getVoices;
      if (!_isCurrent(session)) return;
      if (availableVoices is! List) {
        debugPrint('Android offline TTS returned an invalid voice list.');
        return;
      }

      final candidates = TtsVoice.fromPlugin(availableVoices)
          .where((voice) => voice.language == requestedLanguage)
          .toList();
      // A language can have several voices. Varying them keeps reviews from
      // sounding monotonous; any that fails is skipped below.
      candidates.shuffle(_random);
      // A region (zh-TW) puts that region's voices first; the language's
      // other voices are still tried when none of them can be selected.
      // Within each, installed offline voices come before network voices
      // (such as Google's), which only speak with a connection.
      int rank(TtsVoice voice) =>
          (requestedRegion == null || voice.isInRegion(requestedRegion)
              ? 0
              : 2) +
          (voice.offline ? 0 : 1);
      mergeSort(candidates, compare: (a, b) => rank(a) - rank(b));

      TtsVoice? selected;
      for (final voice in candidates) {
        if (voice.offline &&
            await _tts.isLanguageInstalled(voice.locale) != true) {
          continue;
        }
        final choice = {'name': voice.name, 'locale': voice.locale};
        final set = await _tts.setVoice(choice);
        // The web plugin answers nothing; the voice is from its own list.
        if (set == 1 || (kIsWeb && set == null)) {
          selected = voice;
          break;
        }
      }
      if (!_isCurrent(session)) return;
      _lastVoice = TtsVoiceUsed(
        text: originalText.trim(),
        requested: requested,
        voice: selected,
      );

      if (selected == null) {
        debugPrint(
          'No TTS voice is available for "$requestedLanguage". Install a '
          'voice in the system text-to-speech settings.',
        );
        return;
      }

      await _tts.awaitSpeakCompletion(true);
      // Every await above is a chance for stop() to have run. The native-TTS
      // flag is only set below, so stop() could not have halted the engine.
      if (!_isCurrent(session)) return;
      _currentlyPlayingKey = 'tts_${originalText.trim()}';
      _isPlaying = true;
      _isSpeakingWithNativeTts = true;
      notifyListeners();
      await _tts.speak(cleanText);
    } catch (e) {
      debugPrint('Android offline TTS failed: $e');
    } finally {
      if (_isCurrent(session)) {
        _isSpeakingWithNativeTts = false;
        _isPlaying = false;
        _currentlyPlayingKey = null;
        notifyListeners();
      }
    }
  }

  /// Plays a single audio source.
  /// If it is a remote URL:
  /// - If already cached locally, plays the local file instantly with 0 latency.
  /// - If not cached yet, downloads it and plays the saved file, or streams it when it takes long to download.
  ///   An `http://` URL is fetched over HTTPS ([lessonMediaUrl]).
  ///
  /// [onFailed] is called when the audio cannot be loaded or played, unless it
  /// was stopped or replaced by another playback in the meantime.
  Future<void> playAudio(
    String? urlOrPath, {
    String? playingKey,
    VoidCallback? onFailed,
  }) async {
    if (urlOrPath == null || urlOrPath.trim().isEmpty) return;
    await _playAudio(
      urlOrPath.trim(),
      ++_generation,
      playingKey: playingKey,
      onFailed: onFailed,
    );
  }

  Future<void> _playAudio(
    String trimmed,
    int session, {
    String? playingKey,
    VoidCallback? onFailed,
    bool isTts = false,
  }) async {
    try {
      await _haltPlayback();
      if (!_isCurrent(session)) return;

      _currentlyPlayingKey = playingKey ?? trimmed;
      _isPlaying = true;
      notifyListeners();

      final completer = _activePlaybackCompleter = Completer<void>();

      Source source;
      final isRemote =
          trimmed.startsWith('http://') || trimmed.startsWith('https://');

      if (isRemote) {
        // Ensure cache directory exists
        if (_cacheDir == null) {
          await _initCacheDir();
          if (!_isCurrent(session)) return;
        }

        final cachePath = _cacheDir != null ? _getCacheFilePath(trimmed) : null;
        final cachedFile = cachePath != null ? File(cachePath) : null;

        if (cachedFile != null &&
            cachedFile.existsSync() &&
            cachedFile.lengthSync() > 200) {
          // Play from local cache (0 latency, 100% offline!)
          source = DeviceFileSource(cachePath!);
        } else if (isTts) {
          // Stream immediately on first run
          source = UrlSource(trimmed);
          // And download in the background for offline caching
          if (cachePath != null) {
            unawaited(_downloadAndCache(trimmed, cachePath));
          }
        } else {
          source = await _firstPlay(trimmed, cachePath);
          if (!_isCurrent(session)) return;
        }
      } else if (trimmed.startsWith('assets/')) {
        source = AssetSource(trimmed.replaceFirst('assets/', ''));
      } else {
        source = DeviceFileSource(trimmed);
      }

      await _player.play(source);
      await completer.future.timeout(
        const Duration(seconds: 10),
        onTimeout: () {},
      );
    } catch (e) {
      debugPrint('Audio playback error: $e');
      if (_isCurrent(session)) onFailed?.call();
    } finally {
      // A stopped or superseded playback must leave the state alone: stop()
      // already reset it, or a newer playback now owns it.
      if (_isCurrent(session)) {
        _isPlaying = false;
        _currentlyPlayingKey = null;
        notifyListeners();
      }
    }
  }

  /// Plays vocab first (audio URL or TTS), then waits and plays the chosen sentence (audio URL or TTS).
  ///
  /// [stop] (or any newer playback) cancels the whole sequence, including the
  /// pause between the two clips and the sentence that has not started yet.
  Future<void> playAnswerSequence({
    String? vocabAudio,
    String? vocabText,
    String? sentenceAudio,
    String? sentenceText,
    String? targetLanguage,
  }) async {
    final session = ++_generation;
    await _haltPlayback();
    if (!_isCurrent(session)) return;

    // 1. Play vocab audio if URL exists, else speak vocabText via TTS
    if (vocabAudio != null && vocabAudio.trim().isNotEmpty) {
      await _playAudio(vocabAudio.trim(), session);
    } else if (vocabText != null && vocabText.trim().isNotEmpty) {
      await _speak(vocabText, session, language: targetLanguage);
    }
    if (!_isCurrent(session)) return;

    // Small pleasant pause between word and sentence
    await Future.delayed(const Duration(milliseconds: 350));
    if (!_isCurrent(session)) return;

    // 2. Play sentence audio if URL exists, else speak sentenceText via TTS
    if (sentenceAudio != null && sentenceAudio.trim().isNotEmpty) {
      await _playAudio(sentenceAudio.trim(), session);
    } else if (sentenceText != null && sentenceText.trim().isNotEmpty) {
      await _speak(sentenceText, session, language: targetLanguage);
    }
  }

  /// Stops whatever is playing and cancels any answer sequence in progress.
  Future<void> stop() async {
    _generation++;
    await _haltPlayback();
  }

  /// Silences the players and resets the playing state, without cancelling the
  /// playback session that called it (see [_generation]).
  Future<void> _haltPlayback() async {
    try {
      final completer = _activePlaybackCompleter;
      if (completer != null && !completer.isCompleted) {
        completer.complete();
      }
      await _player.stop();
      if (_isSpeakingWithNativeTts) {
        await _tts.stop();
      }
    } catch (e) {
      debugPrint('Error stopping audio: $e');
    } finally {
      _isSpeakingWithNativeTts = false;
      _isPlaying = false;
      _currentlyPlayingKey = null;
      if (!_isDisposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _voiceListLifecycle?.dispose();
    _completeSub?.cancel();
    _player.dispose();
    if (_isSpeakingWithNativeTts) {
      _tts.stop();
    }
    super.dispose();
  }
}
