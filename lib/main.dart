import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'strings.dart';

const Color kPrimary = Color(0xFF4338CA);

class ScanItem {
  final String text;
  final DateTime time;
  ScanItem(this.text, this.time);

  Map<String, dynamic> toJson() => {'t': text, 'd': time.toIso8601String()};
  factory ScanItem.fromJson(Map<String, dynamic> j) =>
      ScanItem(j['t'] as String, DateTime.parse(j['d'] as String));
}

class AppState extends ChangeNotifier {
  String lang = 'en';
  List<ScanItem> history = [];
  late SharedPreferences _prefs;

  Future<void> load() async {
    _prefs = await SharedPreferences.getInstance();
    final saved = _prefs.getString('lang');
    if (saved != null && kLanguages.containsKey(saved)) {
      lang = saved;
    } else {
      final sys = WidgetsBinding.instance.platformDispatcher.locale.languageCode;
      lang = kLanguages.containsKey(sys) ? sys : 'en';
    }
    final raw = _prefs.getStringList('history') ?? [];
    history = raw
        .map((e) => ScanItem.fromJson(jsonDecode(e) as Map<String, dynamic>))
        .toList();
  }

  Future<void> setLang(String code) async {
    lang = code;
    await _prefs.setString('lang', code);
    notifyListeners();
  }

  Future<void> _save() => _prefs.setStringList(
        'history',
        history.map((e) => jsonEncode(e.toJson())).toList(),
      );

  Future<void> addScan(String text) async {
    history.insert(0, ScanItem(text, DateTime.now()));
    if (history.length > 50) history.removeLast();
    await _save();
    notifyListeners();
  }

  Future<void> removeAt(int i) async {
    history.removeAt(i);
    await _save();
    notifyListeners();
  }

  Future<void> clearHistory() async {
    history.clear();
    await _save();
    notifyListeners();
  }
}

final AppState appState = AppState();

String t(String key) => tr(appState.lang, key);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await appState.load();
  runApp(const TextLensApp());
}

class TextLensApp extends StatelessWidget {
  const TextLensApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        return MaterialApp(
          title: 'TextLens',
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            useMaterial3: true,
            colorScheme: ColorScheme.fromSeed(seedColor: kPrimary),
            scaffoldBackgroundColor: const Color(0xFFF6F7FC),
          ),
          builder: (context, child) => Directionality(
            textDirection:
                appState.lang == 'ar' ? TextDirection.rtl : TextDirection.ltr,
            child: child!,
          ),
          home: const HomeScreen(),
        );
      },
    );
  }
}

void showLanguageSheet(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    builder: (ctx) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              t('language'),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ),
          for (final e in kLanguages.entries)
            ListTile(
              title: Text(e.value),
              trailing: appState.lang == e.key
                  ? const Icon(Icons.check, color: kPrimary)
                  : null,
              onTap: () {
                appState.setLang(e.key);
                Navigator.pop(ctx);
              },
            ),
        ],
      ),
    ),
  );
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final ImagePicker _picker = ImagePicker();
  bool _busy = false;

  void _snack(String msg) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _scan(ImageSource source) async {
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final file = await _picker.pickImage(source: source);
      if (file == null) return;
      setState(() => _busy = true);
      final result =
          await recognizer.processImage(InputImage.fromFilePath(file.path));
      final text = result.text.trim();
      if (!mounted) return;
      if (text.isEmpty) {
        _snack(t('no_text'));
      } else {
        await appState.addScan(text);
        if (!mounted) return;
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => ResultScreen(text: text)),
        );
      }
    } catch (e) {
      if (mounted) _snack('Error: $e');
    } finally {
      await recognizer.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  String _date(DateTime d) => '${d.day}/${d.month}/${d.year}';

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final history = appState.history;
        return Scaffold(
          appBar: AppBar(
            title: const Text(
              'TextLens',
              style: TextStyle(fontWeight: FontWeight.bold, color: kPrimary),
            ),
            backgroundColor: const Color(0xFFF6F7FC),
            actions: [
              IconButton(
                tooltip: t('language'),
                icon: const Icon(Icons.language),
                onPressed: () => showLanguageSheet(context),
              ),
            ],
          ),
          body: Stack(
            children: [
              ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: kPrimary,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t('tagline'),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 16),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: kPrimary,
                            minimumSize: const Size.fromHeight(50),
                          ),
                          onPressed:
                              _busy ? null : () => _scan(ImageSource.camera),
                          child: Text(t('camera')),
                        ),
                        const SizedBox(height: 10),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF5B50E0),
                            foregroundColor: Colors.white,
                            minimumSize: const Size.fromHeight(50),
                          ),
                          onPressed:
                              _busy ? null : () => _scan(ImageSource.gallery),
                          child: Text(t('gallery')),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    t('note'),
                    style: const TextStyle(color: Color(0xFF5B6082), fontSize: 12),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        t('recent'),
                        style: const TextStyle(
                            fontSize: 17, fontWeight: FontWeight.bold),
                      ),
                      if (history.isNotEmpty)
                        TextButton(
                          onPressed: appState.clearHistory,
                          child: Text(t('clear')),
                        ),
                    ],
                  ),
                  if (history.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Center(child: Text(t('empty'))),
                    ),
                  for (int i = 0; i < history.length; i++)
                    Card(
                      elevation: 0,
                      color: Colors.white,
                      child: ListTile(
                        title: Text(
                          history[i].text,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(_date(history[i].time)),
                        trailing: IconButton(
                          tooltip: t('delete'),
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => appState.removeAt(i),
                        ),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => ResultScreen(text: history[i].text),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              if (_busy)
                Container(
                  color: Colors.black54,
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const CircularProgressIndicator(color: Colors.white),
                        const SizedBox(height: 12),
                        Text(
                          t('scanning'),
                          style: const TextStyle(color: Colors.white),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class ResultScreen extends StatefulWidget {
  final String text;
  const ResultScreen({super.key, required this.text});

  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends State<ResultScreen> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.text);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _controller.text));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(t('copied'))));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        return Scaffold(
          appBar: AppBar(title: Text(t('result'))),
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Expanded(
                  child: TextField(
                    controller: _controller,
                    maxLines: null,
                    expands: true,
                    textAlignVertical: TextAlignVertical.top,
                    decoration: InputDecoration(
                      hintText: t('edit_hint'),
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                  ),
                  onPressed: _copy,
                  child: Text(t('copy')),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
