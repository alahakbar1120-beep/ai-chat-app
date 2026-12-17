import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

void main() => runApp(const AiChatApp());

class AiChatApp extends StatelessWidget {
  const AiChatApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AI Chat',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF191919),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF257DE0),
          surface: Color(0xFF1F1F1F),
          onSurface: Color(0xFFF0F0F0),
        ),
        useMaterial3: true,
      ),
      home: const ChatScreen(),
    );
  }
}

class ChatMessage {
  final String role;
  final String content;
  ChatMessage(this.role, this.content);
}

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final List<ChatMessage> _messages = [];
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scroll = ScrollController();
  bool _busy = false;
  String _apiKey = '';
  String _model = 'llama-3.3-70b-versatile';

  @override
  void initState() {
    super.initState();
    _loadPrefs();
  }

  Future<void> _loadPrefs() async {
    final p = await SharedPreferences.getInstance();
    setState(() {
      _apiKey = p.getString('groq_key') ?? '';
      _model = p.getString('groq_model') ?? 'llama-3.3-70b-versatile';
    });
  }

  Future<void> _savePrefs(String key, String model) async {
    final p = await SharedPreferences.getInstance();
    await p.setString('groq_key', key);
    await p.setString('groq_model', model);
    setState(() {
      _apiKey = key;
      _model = model;
    });
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _busy) return;
    if (_apiKey.isEmpty) {
      _openSettings();
      return;
    }
    setState(() {
      _messages.add(ChatMessage('user', text));
      _busy = true;
    });
    _controller.clear();
    _scrollToBottom();

    final history = _messages.map((m) => {'role': m.role, 'content': m.content}).toList();

    try {
      final res = await http.post(
        Uri.parse('https://api.groq.com/openai/v1/chat/completions'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $_apiKey',
        },
        body: jsonEncode({
          'model': _model,
          'messages': history,
          'temperature': 0.7,
          'max_tokens': 1024,
        }),
      );
      final data = jsonDecode(res.body);
      if (res.statusCode != 200) {
        final err = data['error']?['message'] ?? 'Ошибка ${res.statusCode}';
        setState(() => _messages.add(ChatMessage('assistant', err)));
      } else {
        final reply = data['choices'][0]['message']['content'] as String;
        setState(() => _messages.add(ChatMessage('assistant', reply)));
      }
    } catch (e) {
      setState(() => _messages.add(ChatMessage('assistant', 'Сеть недоступна: $e')));
    } finally {
      setState(() => _busy = false);
      _scrollToBottom();
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _openSettings() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1F1F1F),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) => _SettingsSheet(
        apiKey: _apiKey,
        model: _model,
        onSave: _savePrefs,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('AI Chat', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w500)),
            Text('Groq · $_model', style: const TextStyle(fontSize: 12, color: Color(0xFF9A9A9A))),
          ],
        ),
        backgroundColor: const Color(0xFF191919),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            onPressed: _openSettings,
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _messages.isEmpty
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('Чем помочь?', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w500)),
                          SizedBox(height: 8),
                          Text(
                            'Напишите сообщение, чтобы начать диалог с моделью Groq.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Color(0xFF9A9A9A), fontSize: 14),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.all(16),
                    itemCount: _messages.length + (_busy ? 1 : 0),
                    itemBuilder: (ctx, i) {
                      if (_busy && i == _messages.length) {
                        return const _TypingIndicator();
                      }
                      final m = _messages[i];
                      final isUser = m.role == 'user';
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Row(
                          mainAxisAlignment: isUser ? MainAxisAlignment.end : MainAxisAlignment.start,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (!isUser)
                              Container(
                                width: 28, height: 28,
                                decoration: const BoxDecoration(
                                  color: Color(0xFFD97757),
                                  shape: BoxShape.circle,
                                ),
                                alignment: Alignment.center,
                                child: const Text('AI', style: TextStyle(color: Color(0xFF191919), fontSize: 12, fontWeight: FontWeight.w600)),
                              ),
                            if (!isUser) const SizedBox(width: 10),
                            Flexible(
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                decoration: BoxDecoration(
                                  color: isUser ? const Color(0xFF4F4F4F) : const Color(0xFF1F1F1F),
                                  borderRadius: BorderRadius.only(
                                    topLeft: const Radius.circular(22),
                                    topRight: const Radius.circular(22),
                                    bottomLeft: Radius.circular(isUser ? 22 : 6),
                                    bottomRight: Radius.circular(isUser ? 6 : 22),
                                  ),
                                ),
                                child: Text(m.content, style: const TextStyle(fontSize: 15, height: 1.5)),
                              ),
                            ),
                            if (isUser) const SizedBox(width: 10),
                            if (isUser)
                              Container(
                                width: 28, height: 28,
                                decoration: const BoxDecoration(
                                  color: Color(0xFF4F4F4F),
                                  shape: BoxShape.circle,
                                ),
                                alignment: Alignment.center,
                                child: const Text('Вы', style: TextStyle(color: Color(0xFFF0F0F0), fontSize: 11, fontWeight: FontWeight.w600)),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: Color(0xFF484848))),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 44),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1F1F1F),
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: TextField(
                      controller: _controller,
                      minLines: 1,
                      maxLines: 5,
                      style: const TextStyle(fontSize: 15),
                      decoration: const InputDecoration(
                        hintText: 'Сообщение...',
                        hintStyle: TextStyle(color: Color(0xFF9A9A9A)),
                        border: InputBorder.none,
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 40, height: 40,
                  child: ElevatedButton(
                    onPressed: (_controller.text.trim().isEmpty || _busy) ? null : _send,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF257DE0),
                      foregroundColor: Colors.white,
                      padding: EdgeInsets.zero,
                      shape: const CircleBorder(),
                    ),
                    child: const Icon(Icons.send_rounded, size: 18),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TypingIndicator extends StatelessWidget {
  const _TypingIndicator();
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Container(
            width: 28, height: 28,
            decoration: const BoxDecoration(color: Color(0xFFD97757), shape: BoxShape.circle),
            alignment: Alignment.center,
            child: const Text('AI', style: TextStyle(color: Color(0xFF191919), fontSize: 12, fontWeight: FontWeight.w600)),
          ),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            decoration: BoxDecoration(
              color: const Color(0xFF1F1F1F),
              borderRadius: BorderRadius.circular(22),
            ),
            child: const _Dots(),
          ),
        ],
      ),
    );
  }
}

class _Dots extends StatefulWidget {
  const _Dots();
  @override
  State<_Dots> createState() => _DotsState();
}

class _DotsState extends State<_Dots> with SingleTickerProviderStateMixin {
  late AnimationController _c;
  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat();
  }
  @override
  void dispose() { _c.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(3, (i) {
            final t = (_c.value - i * 0.2).clamp(0.0, 1.0);
            final opacity = 0.3 + 0.7 * (1 - (t - 0.5).abs() * 2).clamp(0.0, 1.0);
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Opacity(
                opacity: opacity,
                child: Container(width: 6, height: 6, decoration: const BoxDecoration(color: Color(0xFF9A9A9A), shape: BoxShape.circle)),
              ),
            );
          }),
        );
      },
    );
  }
}

class _SettingsSheet extends StatefulWidget {
  final String apiKey;
  final String model;
  final Future<void> Function(String, String) onSave;
  const _SettingsSheet({required this.apiKey, required this.model, required this.onSave});
  @override
  State<_SettingsSheet> createState() => _SettingsSheetState();
}

class _SettingsSheetState extends State<_SettingsSheet> {
  late final TextEditingController _keyCtrl;
  late String _model;
  @override
  void initState() {
    super.initState();
    _keyCtrl = TextEditingController(text: widget.apiKey);
    _model = widget.model;
  }
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Настройки', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
            const SizedBox(height: 14),
            const Text('Groq API Key', style: TextStyle(fontSize: 12, color: Color(0xFF9A9A9A))),
            const SizedBox(height: 6),
            TextField(
              controller: _keyCtrl,
              obscureText: true,
              decoration: InputDecoration(
                hintText: 'gsk_...',
                filled: true,
                fillColor: const Color(0xFF191919),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFF484848))),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFF484848))),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFF257DE0))),
              ),
            ),
            const SizedBox(height: 14),
            const Text('Модель', style: TextStyle(fontSize: 12, color: Color(0xFF9A9A9A))),
            const SizedBox(height: 6),
            DropdownButtonFormField<String>(
              value: _model,
              items: const [
                DropdownMenuItem(value: 'llama-3.3-70b-versatile', child: Text('llama-3.3-70b-versatile')),
                DropdownMenuItem(value: 'llama-3.1-8b-instant', child: Text('llama-3.1-8b-instant')),
                DropdownMenuItem(value: 'mixtral-8x7b-32768', child: Text('mixtral-8x7b-32768')),
              ],
              onChanged: (v) => setState(() => _model = v!),
              decoration: InputDecoration(
                filled: true,
                fillColor: const Color(0xFF191919),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFF484848))),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFF484848))),
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () {
                widget.onSave(_keyCtrl.text.trim(), _model);
                Navigator.pop(context);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF4F4F4F),
                foregroundColor: const Color(0xFFF0F0F0),
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
              ),
              child: const Text('Сохранить', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}
