import 'dart:async';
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
        dividerColor: const Color(0xFF484848),
      ),
      home: const ChatScreen(),
    );
  }
}

class ChatMessage {
  final int id;
  final String role;
  final String content;
  ChatMessage(this.id, this.role, this.content);
}

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final List<ChatMessage> _messages = <ChatMessage>[];
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scroll = ScrollController();
  bool _busy = false;
  bool _sendPressed = false;
  String _apiKey = '';
  String _model = 'llama-3.3-70b-versatile';
  int _nextId = 0;

  @override
  void initState() {
    super.initState();
    _loadPrefs();
  }

  @override
  void dispose() {
    _controller.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _loadPrefs() async {
    final p = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _apiKey = p.getString('groq_key') ?? '';
      _model = p.getString('groq_model') ?? 'llama-3.3-70b-versatile';
    });
  }

  Future<void> _savePrefs(String key, String model) async {
    final p = await SharedPreferences.getInstance();
    await p.setString('groq_key', key);
    await p.setString('groq_model', model);
    if (!mounted) return;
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
      _messages.add(ChatMessage(_nextId++, 'user', text));
      _busy = true;
    });
    _controller.clear();
    _scrollToBottom();

    final history =
        _messages.map((m) => {'role': m.role, 'content': m.content}).toList();

    try {
      final res = await http
          .post(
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
          )
          .timeout(const Duration(seconds: 30));

      dynamic data;
      try {
        data = jsonDecode(res.body);
      } catch (_) {
        data = null;
      }

      if (!mounted) return;
      if (res.statusCode != 200) {
        final err = (data is Map &&
                data['error'] is Map &&
                data['error']['message'] is String)
            ? data['error']['message'] as String
            : 'Ошибка ${res.statusCode}';
        setState(() => _messages.add(ChatMessage(_nextId++, 'assistant', err)));
      } else {
        String reply = '';
        if (data is Map &&
            data['choices'] is List &&
            (data['choices'] as List).isNotEmpty) {
          final choice = (data['choices'] as List).first;
          if (choice is Map && choice['message'] is Map) {
            final content = choice['message']['content'];
            if (content is String) reply = content;
          }
        }
        if (reply.isEmpty) reply = 'Пустой ответ модели.';
        setState(() => _messages.add(ChatMessage(_nextId++, 'assistant', reply)));
      }
    } on TimeoutException {
      if (!mounted) return;
      setState(() => _messages
          .add(ChatMessage(_nextId++, 'assistant', 'Превышено время ожидания.')));
    } catch (e) {
      if (!mounted) return;
      setState(() => _messages
          .add(ChatMessage(_nextId++, 'assistant', 'Сеть недоступна: $e')));
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        _scrollToBottom();
      }
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  void _openSettings() {
    showModalBottomSheet<void>(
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
            const Text('AI Chat',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w500)),
            Text('Groq · $_model',
                style: const TextStyle(fontSize: 12, color: Color(0xFF9A9A9A))),
          ],
        ),
        backgroundColor: const Color(0xFF191919),
        elevation: 0,
        scrolledUnderElevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            onPressed: _openSettings,
            tooltip: 'Настройки',
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _messages.isEmpty
                ? const _EmptyState()
                : ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    itemCount: _messages.length + (_busy ? 1 : 0),
                    itemBuilder: (ctx, i) {
                      if (_busy && i == _messages.length) {
                        return const _TypingIndicator();
                      }
                      final m = _messages[i];
                      final isUser = m.role == 'user';
                      return TweenAnimationBuilder<double>(
                        tween: Tween<double>(begin: 0.0, end: 1.0),
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        child: _MessageRow(message: m, isUser: isUser),
                        builder: (context, value, child) {
                          return Opacity(
                            opacity: value,
                            child: Transform.translate(
                              offset: Offset(0, (1 - value) * 10),
                              child: child,
                            ),
                          );
                        },
                      );
                    },
                  ),
          ),
          _InputBar(
            controller: _controller,
            busy: _busy,
            sendPressed: _sendPressed,
            onPressedChanged: (v) => setState(() => _sendPressed = v),
            onSend: _send,
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: const BoxDecoration(
                color: Color(0xFF1F1F1F),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: const Icon(Icons.chat_bubble_outline_rounded,
                  color: Color(0xFFD97757), size: 26),
            ),
            const SizedBox(height: 16),
            const Text('Чем помочь?',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w500)),
            const SizedBox(height: 8),
            const Text(
              'Напишите сообщение, чтобы начать диалог с моделью Groq.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xFF9A9A9A), fontSize: 14, height: 1.5),
            ),
          ],
        ),
      ),
    );
  }
}

class _MessageRow extends StatelessWidget {
  final ChatMessage message;
  final bool isUser;

  const _MessageRow({required this.message, required this.isUser});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        mainAxisAlignment:
            isUser ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!isUser) ...[
            Container(
              width: 28,
              height: 28,
              decoration: const BoxDecoration(
                color: Color(0xFFD97757),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: const Text('AI',
                  style: TextStyle(
                      color: Color(0xFF191919),
                      fontSize: 12,
                      fontWeight: FontWeight.w600)),
            ),
            const SizedBox(width: 10),
          ],
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: isUser
                    ? const Color(0xFF4F4F4F)
                    : const Color(0xFF1F1F1F),
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(22),
                  topRight: const Radius.circular(22),
                  bottomLeft: Radius.circular(isUser ? 22 : 6),
                  bottomRight: Radius.circular(isUser ? 6 : 22),
                ),
              ),
              child: Text(message.content,
                  style: const TextStyle(fontSize: 15, height: 1.5)),
            ),
          ),
          if (isUser) ...[
            const SizedBox(width: 10),
            Container(
              width: 28,
              height: 28,
              decoration: const BoxDecoration(
                color: Color(0xFF4F4F4F),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: const Text('Вы',
                  style: TextStyle(
                      color: Color(0xFFF0F0F0),
                      fontSize: 11,
                      fontWeight: FontWeight.w600)),
            ),
          ],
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
            width: 28,
            height: 28,
            decoration: const BoxDecoration(
                color: Color(0xFFD97757), shape: BoxShape.circle),
            alignment: Alignment.center,
            child: const Text('AI',
                style: TextStyle(
                    color: Color(0xFF191919),
                    fontSize: 12,
                    fontWeight: FontWeight.w600)),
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
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(3, (i) {
            final t = (_c.value - i * 0.2).clamp(0.0, 1.0);
            final opacity =
                0.3 + 0.7 * (1 - (t - 0.5).abs() * 2).clamp(0.0, 1.0);
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Opacity(
                opacity: opacity,
                child: Container(
                  width: 6,
                  height: 6,
                  decoration: const BoxDecoration(
                      color: Color(0xFF9A9A9A), shape: BoxShape.circle),
                ),
              ),
            );
          }),
        );
      },
    );
  }
}

class _InputBar extends StatelessWidget {
  final TextEditingController controller;
  final bool busy;
  final bool sendPressed;
  final ValueChanged<bool> onPressedChanged;
  final VoidCallback onSend;

  const _InputBar({
    required this.controller,
    required this.busy,
    required this.sendPressed,
    required this.onPressedChanged,
    required this.onSend,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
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
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF1F1F1F),
                  borderRadius: BorderRadius.circular(22),
                ),
                child: TextField(
                  controller: controller,
                  minLines: 1,
                  maxLines: 5,
                  style: const TextStyle(fontSize: 15),
                  decoration: const InputDecoration(
                    hintText: 'Сообщение...',
                    hintStyle: TextStyle(color: Color(0xFF9A9A9A)),
                    border: InputBorder.none,
                  ),
                  onChanged: (_) {},
                ),
              ),
            ),
            const SizedBox(width: 8),
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: controller,
              builder: (context, value, _) {
                final empty = value.text.trim().isEmpty;
                final disabled = busy || empty;
                return GestureDetector(
                  onTapDown: disabled ? null : (_) => onPressedChanged(true),
                  onTapUp: disabled
                      ? null
                      : (_) {
                          onPressedChanged(false);
                          onSend();
                        },
                  onTapCancel: () => onPressedChanged(false),
                  child: AnimatedScale(
                    scale: sendPressed ? 0.92 : 1.0,
                    duration: const Duration(milliseconds: 120),
                    curve: Curves.easeOut,
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: disabled
                            ? const Color(0xFF313131)
                            : const Color(0xFF257DE0),
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: const Icon(Icons.send_rounded,
                          size: 18, color: Colors.white),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsSheet extends StatefulWidget {
  final String apiKey;
  final String model;
  final Future<void> Function(String, String) onSave;

  const _SettingsSheet({
    required this.apiKey,
    required this.model,
    required this.onSave,
  });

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
  void dispose() {
    _keyCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Настройки',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
            const SizedBox(height: 14),
            const Text('Groq API Key',
                style: TextStyle(fontSize: 12, color: Color(0xFF9A9A9A))),
            const SizedBox(height: 6),
            TextField(
              controller: _keyCtrl,
              obscureText: true,
              decoration: InputDecoration(
                hintText: 'gsk_...',
                filled: true,
                fillColor: const Color(0xFF191919),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: Color(0xFF484848)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: Color(0xFF484848)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: Color(0xFF257DE0)),
                ),
              ),
            ),
            const SizedBox(height: 14),
            const Text('Модель',
                style: TextStyle(fontSize: 12, color: Color(0xFF9A9A9A))),
            const SizedBox(height: 6),
            DropdownButtonFormField<String>(
              value: _model,
              items: const [
                DropdownMenuItem(
                    value: 'llama-3.3-70b-versatile',
                    child: Text('llama-3.3-70b-versatile')),
                DropdownMenuItem(
                    value: 'llama-3.1-8b-instant',
                    child: Text('llama-3.1-8b-instant')),
                DropdownMenuItem(
                    value: 'mixtral-8x7b-32768',
                    child: Text('mixtral-8x7b-32768')),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _model = v);
              },
              decoration: InputDecoration(
                filled: true,
                fillColor: const Color(0xFF1F1F1F),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: Color(0xFF484848)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: Color(0xFF484848)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: Color(0xFF257DE0)),
                ),
              ),
            ),
            const SizedBox(height: 16),
            _SaveButton(
              onPressed: () {
                widget.onSave(_keyCtrl.text.trim(), _model);
                Navigator.pop(context);
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

class _SaveButton extends StatefulWidget {
  final VoidCallback onPressed;
  const _SaveButton({required this.onPressed});

  @override
  State<_SaveButton> createState() => _SaveButtonState();
}

class _SaveButtonState extends State<_SaveButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onPressed();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.97 : 1.0,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 13),
          decoration: BoxDecoration(
            color: const Color(0xFF4F4F4F),
            borderRadius: BorderRadius.circular(22),
          ),
          alignment: Alignment.center,
          child: const Text('Сохранить',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
        ),
      ),
    );
  }
}
