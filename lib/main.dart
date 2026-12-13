import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import 'package:url_launcher/url_launcher.dart';

const String kDeveloperName = 'BASHAR';
const String kWhatsappNumber = '967773332124';
const String kInstagramUrl =
    'https://www.instagram.com/sjn5t?gwpx=OTA0N2N1c250dGU3';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
    ),
  );
  runApp(const BasharDownloaderApp());
}

class BasharDownloaderApp extends StatelessWidget {
  const BasharDownloaderApp({super.key});

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF0F766E),
      brightness: Brightness.light,
    );

    return MaterialApp(
      title: 'BASHAR - تنزيل الفيديوهات',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: colorScheme,
        scaffoldBackgroundColor: const Color(0xFFF4F7F6),
        cardTheme: CardTheme(
          color: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: Colors.grey.shade200),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFFF9FBFA),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: Colors.grey.shade300),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: Colors.grey.shade300),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: colorScheme.primary, width: 1.8),
          ),
        ),
      ),
      builder: (context, child) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: const DownloaderHomePage(),
    );
  }
}

class MediaResult {
  final String title;
  final String platform;
  final String downloadUrl;
  final String? thumbnailUrl;

  const MediaResult({
    required this.title,
    required this.platform,
    required this.downloadUrl,
    this.thumbnailUrl,
  });
}

class MediaExtractorService {
  Future<bool> hasInternetConnection() async {
    try {
      final result = await InternetAddress.lookup('example.com')
          .timeout(const Duration(seconds: 5));
      return result.isNotEmpty && result.first.rawAddress.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  String detectPlatform(String rawUrl) {
    final lower = rawUrl.toLowerCase();
    if (lower.contains('instagram.com') || lower.contains('instagr.am')) {
      return 'إنستغرام';
    }
    if (lower.contains('tiktok.com') || lower.contains('vm.tiktok.com')) {
      return 'تيك توك';
    }
    if (lower.contains('whatsapp.com') || lower.contains('wa.me')) {
      return 'واتساب';
    }
    if (lower.contains('facebook.com') || lower.contains('fb.watch')) {
      return 'فيسبوك';
    }
    if (lower.contains('youtu.be') || lower.contains('youtube.com')) {
      return 'يوتيوب';
    }
    if (lower.contains('x.com') || lower.contains('twitter.com')) {
      return 'إكس (تويتر)';
    }
    if (lower.contains('pinterest.com') || lower.contains('pin.it')) {
      return 'بينتريست';
    }
    if (lower.contains('snapchat.com')) {
      return 'سناب شات';
    }
    return 'منصة اجتماعية';
  }

  String? extractFirstUrl(String text) {
    final regExp = RegExp(
      r'https?://[^\s<>"{}|\^`\[\]]+',
      caseSensitive: false,
    );
    final match = regExp.firstMatch(text.trim());
    if (match == null) return null;
    final cleaned = match.group(0)!.replaceAll(RegExp(r'[)\],.!?]+$'), '');
    final uri = Uri.tryParse(cleaned);
    if (uri == null || !(uri.isScheme('http') || uri.isScheme('https'))) {
      return null;
    }
    return cleaned;
  }

  Future<MediaResult> fetchVideoWithoutWatermark(String pageUrl) async {
    final platform = detectPlatform(pageUrl);
    final encodedUrl = Uri.encodeComponent(pageUrl);

    final lowerUrl = pageUrl.toLowerCase();
    if (lowerUrl.endsWith('.mp4') ||
        lowerUrl.endsWith('.mov') ||
        lowerUrl.endsWith('.webm')) {
      return MediaResult(
        title: 'فيديو مباشر ($platform)',
        platform: platform,
        downloadUrl: pageUrl,
      );
    }

    final cobaltEndpoint = Uri.parse('https://api.cobalt.tools/');
    final cobaltResponse = await http
        .post(
          cobaltEndpoint,
          headers: {
            'Accept': 'application/json',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'url': pageUrl,
            'downloadMode': 'auto',
            'tiktokFullAudio': false,
          }),
        )
        .timeout(const Duration(seconds: 25));

    if (cobaltResponse.statusCode >= 200 && cobaltResponse.statusCode < 300) {
      final decoded = jsonDecode(cobaltResponse.body);
      if (decoded is Map<String, dynamic>) {
        final status = decoded['status']?.toString() ?? '';
        final directUrl = decoded['url']?.toString();
        if (directUrl != null && directUrl.isNotEmpty) {
          return MediaResult(
            title: 'فيديو من $platform',
            platform: platform,
            downloadUrl: directUrl,
          );
        }
        if (status == 'picker' && decoded['picker'] is List) {
          final items = decoded['picker'] as List;
          for (final item in items) {
            if (item is Map<String, dynamic>) {
              final itemUrl = item['url']?.toString();
              final itemType = item['type']?.toString() ?? '';
              if (itemUrl != null &&
                  itemUrl.isNotEmpty &&
                  itemType != 'photo') {
                return MediaResult(
                  title: 'فيديو من $platform',
                  platform: platform,
                  downloadUrl: itemUrl,
                  thumbnailUrl: item['thumb']?.toString(),
                );
              }
            }
          }
        }
        if (status == 'error') {
          final errMsg = decoded['error'] is Map<String, dynamic>
              ? (decoded['error']['code']?.toString() ?? 'تعذر استخراج الفيديو')
              : 'تعذر استخراج الفيديو';
          throw Exception('تعذر استخراج الفيديو بدون علامة مائية ($errMsg).');
        }
      }
    }

    final pageResponse = await http
        .get(
          Uri.parse(pageUrl),
          headers: {
            'User-Agent':
                'Mozilla/5.0 (Linux; Android 14; Mobile) AppleWebKit/537.36',
          },
        )
        .timeout(const Duration(seconds: 20));

    if (pageResponse.statusCode >= 200 && pageResponse.statusCode < 300) {
      final html = pageResponse.body;
      final mp4Match = RegExp(
        r'(https?:\/\/[^"\s]+\.mp4[^"\s]*)',
        caseSensitive: false,
      ).firstMatch(html);
      if (mp4Match != null) {
        final rawCandidate = mp4Match.group(1)!.replaceAll(r'\/', '/');
        return MediaResult(
          title: 'فيديو من $platform',
          platform: platform,
          downloadUrl: rawCandidate,
        );
      }
    }

    throw Exception(
      'لم يتم العثور على رابط فيديو قابل للتنزيل بدون علامة مائية لهذا الرابط (قد يكون خاصًا أو غير مدعوم حاليًا: $encodedUrl).',
    );
  }

  Future<File> downloadVideoFile({
    required String downloadUrl,
    required String platform,
    required void Function(double progress) onProgress,
  }) async {
    final request = http.Request('GET', Uri.parse(downloadUrl));
    request.headers['User-Agent'] =
        'Mozilla/5.0 (Linux; Android 14; Mobile) AppleWebKit/537.36';

    final client = http.Client();
    try {
      final streamedResponse =
          await client.send(request).timeout(const Duration(seconds: 60));
      if (streamedResponse.statusCode < 200 ||
          streamedResponse.statusCode >= 300) {
        throw Exception(
          'فشل تنزيل ملف الفيديو (رمز الحالة: ${streamedResponse.statusCode}).',
        );
      }

      final totalBytes = streamedResponse.contentLength ?? -1;
      int receivedBytes = 0;

      Directory targetDir;
      if (Platform.isAndroid) {
        final publicDownloads = Directory('/storage/emulated/0/Download');
        if (await publicDownloads.exists()) {
          targetDir = publicDownloads;
        } else {
          targetDir = await getApplicationDocumentsDirectory();
        }
      } else {
        targetDir = await getApplicationDocumentsDirectory();
      }

      final safePlatform = platform.replaceAll(RegExp(r'[^a-zA-Z0-9\u0600-\u06FF]+'), '_');
      final fileName =
          'BASHAR_${safePlatform}_${DateTime.now().millisecondsSinceEpoch}.mp4';
      final outputFile = File('${targetDir.path}/$fileName');

      final sink = outputFile.openWrite();
      await for (final chunk in streamedResponse.stream) {
        sink.add(chunk);
        receivedBytes += chunk.length;
        if (totalBytes > 0) {
          onProgress((receivedBytes / totalBytes).clamp(0.0, 1.0));
        }
      }
      await sink.flush();
      await sink.close();
      onProgress(1.0);
      return outputFile;
    } finally {
      client.close();
    }
  }
}

class DownloaderHomePage extends StatefulWidget {
  const DownloaderHomePage({super.key});

  @override
  State<DownloaderHomePage> createState() => _DownloaderHomePageState();
}

class _DownloaderHomePageState extends State<DownloaderHomePage> {
  final TextEditingController _urlController = TextEditingController();
  final MediaExtractorService _service = MediaExtractorService();

  StreamSubscription<List<SharedMediaFile>>? _shareSub;
  bool _isProcessing = false;
  double _downloadProgress = 0.0;
  String _statusText = '';
  String? _errorMessage;
  File? _savedVideoFile;
  MediaResult? _lastMedia;

  @override
  void initState() {
    super.initState();
    _initSharingIntent();
  }

  void _initSharingIntent() {
    ReceiveSharingIntent.instance.getInitialMedia().then((files) {
      if (files.isNotEmpty) {
        _handleIncomingSharedText(files.first.path);
        ReceiveSharingIntent.instance.reset();
      }
    });

    _shareSub = ReceiveSharingIntent.instance.getMediaStream().listen(
      (files) {
        if (files.isNotEmpty) {
          _handleIncomingSharedText(files.first.path);
          ReceiveSharingIntent.instance.reset();
        }
      },
      onError: (_) {
        if (!mounted) return;
        setState(() {
          _errorMessage = 'تعذر استقبال الرابط المشارك.';
        });
      },
    );
  }

  void _handleIncomingSharedText(String rawText) {
    final extracted = _service.extractFirstUrl(rawText);
    if (extracted != null) {
      _urlController.text = extracted;
      _startDownloadFlow(extracted);
    } else if (rawText.trim().isNotEmpty) {
      _urlController.text = rawText.trim();
      setState(() {
        _errorMessage = 'الرجاء التأكد من أن النص المشارك يحتوي على رابط صحيح.';
      });
    }
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (text.isEmpty) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'الحافظة فارغة.';
      });
      return;
    }
    final extracted = _service.extractFirstUrl(text) ?? text;
    _urlController.text = extracted;
    setState(() {
      _errorMessage = null;
    });
  }

  Future<void> _requestStoragePermissionIfNeeded() async {
    if (!Platform.isAndroid) return;
    if (await Permission.storage.isDenied) {
      await Permission.storage.request();
    }
  }

  Future<void> _startDownloadFlow([String? overrideInput]) async {
    final rawInput = (overrideInput ?? _urlController.text).trim();
    final url = _service.extractFirstUrl(rawInput);

    if (url == null) {
      setState(() {
        _errorMessage = 'أدخل رابط فيديو صالحًا (إنستغرام، تيك توك، واتساب، وغيرها).';
        _savedVideoFile = null;
      });
      return;
    }

    setState(() {
      _isProcessing = true;
      _downloadProgress = 0.0;
      _errorMessage = null;
      _savedVideoFile = null;
      _lastMedia = null;
      _statusText = 'جاري التحقق من الاتصال بالإنترنت...';
    });

    final online = await _service.hasInternetConnection();
    if (!online) {
      if (!mounted) return;
      setState(() {
        _isProcessing = false;
        _errorMessage = 'لا يوجد اتصال بالإنترنت. تحقق من الشبكة ثم حاول مجددًا.';
      });
      return;
    }

    try {
      setState(() {
        _statusText = 'جاري استخراج الفيديو بدون علامة مائية...';
      });
      final media = await _service.fetchVideoWithoutWatermark(url);
      if (!mounted) return;
      setState(() {
        _lastMedia = media;
        _statusText = 'جاري تنزيل الفيديو...';
      });

      await _requestStoragePermissionIfNeeded();

      final file = await _service.downloadVideoFile(
        downloadUrl: media.downloadUrl,
        platform: media.platform,
        onProgress: (p) {
          if (!mounted) return;
          setState(() {
            _downloadProgress = p;
          });
        },
      );

      if (!mounted) return;
      setState(() {
        _isProcessing = false;
        _savedVideoFile = file;
        _statusText = 'تم التنزيل بنجاح';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isProcessing = false;
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _openDownloadedFile() async {
    final file = _savedVideoFile;
    if (file == null) return;
    await OpenFilex.open(file.path);
  }

  Future<void> _openWhatsApp() async {
    final uri = Uri.parse('https://wa.me/$kWhatsappNumber');
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && mounted) {
      setState(() {
        _errorMessage = 'تعذر فتح واتساب.';
      });
    }
  }

  Future<void> _openInstagram() async {
    final uri = Uri.parse(kInstagramUrl);
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && mounted) {
      setState(() {
        _errorMessage = 'تعذر فتح إنستغرام.';
      });
    }
  }

  @override
  void dispose() {
    _shareSub?.cancel();
    _urlController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'تنزيل بدون علامة مائية',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0.5,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'ألصق رابط الفيديو أو شاركه مباشرة إلى التطبيق',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'يدعم إنستغرام، تيك توك، واتساب، وغيرها من المنصات',
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.grey.shade600,
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _urlController,
                        keyboardType: TextInputType.url,
                        textDirection: TextDirection.ltr,
                        decoration: InputDecoration(
                          hintText: 'https://...',
                          prefixIcon: const Icon(Icons.link),
                          suffixIcon: IconButton(
                            tooltip: 'لصق',
                            icon: const Icon(Icons.content_paste),
                            onPressed: _isProcessing ? null : _pasteFromClipboard,
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      FilledButton.icon(
                        onPressed: _isProcessing ? null : () => _startDownloadFlow(),
                        icon: const Icon(Icons.download_rounded),
                        label: const Text(
                          'تنزيل الفيديو',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (_isProcessing) ...[
                const SizedBox(height: 14),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2.2),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                _statusText,
                                style: const TextStyle(fontWeight: FontWeight.w600),
                              ),
                            ),
                            Text('${(_downloadProgress * 100).toStringAsFixed(0)}%'),
                          ],
                        ),
                        const SizedBox(height: 10),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LinearProgressIndicator(
                            value: _downloadProgress > 0 ? _downloadProgress : null,
                            minHeight: 8,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              if (_errorMessage != null) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.red.shade50,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.red.shade200),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.error_outline, color: Colors.red.shade700),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _errorMessage!,
                          style: TextStyle(color: Colors.red.shade900),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (_savedVideoFile != null) ...[
                const SizedBox(height: 14),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.check_circle, color: colorScheme.primary),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'تم حفظ الفيديو (${_lastMedia?.platform ?? ''})',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _savedVideoFile!.path,
                          textDirection: TextDirection.ltr,
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey.shade700,
                          ),
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: _openDownloadedFile,
                          icon: const Icon(Icons.play_circle_outline),
                          label: const Text('فتح الفيديو'),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 20),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'مطور وبرمجة BASHAR',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _openWhatsApp,
                              icon: const Icon(Icons.chat),
                              label: const Text('واتساب'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _openInstagram,
                              icon: const Icon(Icons.camera_alt_outlined),
                              label: const Text('إنستغرام'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
