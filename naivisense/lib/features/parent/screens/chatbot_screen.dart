import 'dart:async';
import 'package:flutter/material.dart';
import '../../../data/services/voice_input_service.dart';
import '../../auth/providers/auth_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models/chat_message.dart';
import '../../../data/models/child.dart';
import '../../../data/repositories/chatbot_repository.dart';
import '../../../data/services/error_handler_service.dart';
import '../../../shared/widgets/app_toast.dart';

class ChatbotScreen extends ConsumerStatefulWidget {
  final ChildModel? initialChild;
  final bool clinical;
  const ChatbotScreen({super.key, this.initialChild, this.clinical = false});

  @override
  ConsumerState<ChatbotScreen> createState() => _ChatbotScreenState();
}

class _ChatbotScreenState extends ConsumerState<ChatbotScreen>
    with WidgetsBindingObserver {
  final _controller = TextEditingController();
  final _scrollCtrl = ScrollController();
  final _nameController = TextEditingController();

  int _contextGeneration = 0;
  String? _threadId;
  String? _clinicalChildId;
  final List<ChatMessageModel> _messages = [];

  bool _voiceEnabled = false;
  bool _voiceUsed = false;
  VoiceInputService? _voice;
  bool _sending = false;
  bool _closed = false;
  bool _loading = true;
  bool _needsName = false;
  String? _error;
  String? _childName;
  String? _providerNote;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _init());
  }

  Future<void> _init() async {
    final generation = ++_contextGeneration;
    if (!mounted || generation != _contextGeneration) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    final repository = ref.read(chatbotRepositoryProvider);
    try {
      final thread = await repository.getOrCreateThread(
        childId: _clinicalChildId ?? widget.initialChild?.id,
        childName: _nameController.text.trim().isEmpty
            ? null
            : _nameController.text.trim(),
      );
      final messages = await repository.getMessages(thread.id);
      if (!mounted || generation != _contextGeneration) return;
      _threadId = thread.id;
      _closed = !thread.isActive;
      _clinicalChildId = thread.childId;
      _childName =
          thread.childName ?? widget.initialChild?.name ?? thread.title;
      _messages
        ..clear()
        ..addAll(messages);
      if (!mounted || generation != _contextGeneration) return;
      setState(() {
        _loading = false;
        _needsName = false;
      });
      _scrollToBottom();
      try {
        final status = await repository.status();
        if (!mounted || generation != _contextGeneration) return;
        _voiceEnabled = status['speech_input_enabled'] == true;
        setState(
          () => _providerNote = status['configured'] == true
              ? 'AI availability is checked for each request'
              : 'AI is not configured on the server yet.',
        );
      } catch (_) {
        if (mounted && generation == _contextGeneration) {
          setState(() => _providerNote = 'Could not check AI connection.');
        }
      }
    } catch (e) {
      if (!mounted || generation != _contextGeneration) return;
      final error = ErrorHandlerService.handle(e);
      setState(() {
        _loading = false;
        _error = _loadError(error);
        _needsName =
            error.code == 'CHILD_REQUIRED' || error.code == 'CHILD_NOT_FOUND';
      });
    }
  }

  String _loadError(AppException error) => switch (error.code) {
    'CONNECTION_ERROR' =>
      'Cannot open AI chat. Check your connection and try again.',
    'TIMEOUT' ||
    'AI_TIMEOUT' => 'Opening AI chat took too long. Please try again.',
    _ when (error.statusCode ?? 0) >= 500 =>
      'AI chat could not load right now. Please try again.',
    _ => error.message,
  };

  void _scrollToBottom({bool force = false}) {
    final shouldFollow =
        force ||
        !_scrollCtrl.hasClients ||
        _scrollCtrl.position.extentAfter <= 96;
    if (!shouldFollow) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scrollCtrl.hasClients) {
        if (MediaQuery.disableAnimationsOf(context)) {
          _scrollCtrl.jumpTo(_scrollCtrl.position.maxScrollExtent);
          return;
        }
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _send() async {
    final generation = _contextGeneration;
    final text = _controller.text.trim();

    if (text.isEmpty ||
        _closed ||
        _threadId == null ||
        _sending ||
        _loading ||
        _error != null ||
        _voice?.listening == true ||
        _voice?.busy == true) {
      return;
    }

    unawaited(ref.read(voiceInputProvider).cancel());
    final inputMode = _voiceUsed ? 'speech' : 'text';
    _voiceUsed = false;
    _controller.clear();

    final userMsg = ChatMessageModel(
      id: '',
      threadId: _threadId!,
      role: 'user',
      content: text,
      createdAt: DateTime.now(),
    );

    setState(() {
      _messages.add(userMsg);
      _sending = true;
    });

    _scrollToBottom();

    try {
      final repository = ref.read(chatbotRepositoryProvider);
      final reply = await repository.sendMessage(
        _threadId!,
        text,
        inputMode: inputMode,
      );

      if (!mounted || generation != _contextGeneration) return;

      if (widget.clinical &&
          reply.childId != null &&
          reply.childId != _clinicalChildId) {
        throw const AppException(
          'AI returned a response for a different child. Your message is kept.',
          code: 'AI_CHILD_MISMATCH',
        );
      }
      setState(() {
        _messages.add(reply);
        _childName = reply.childName ?? _childName;
        _sending = false;
      });

      _scrollToBottom();
    } catch (e) {
      if (!mounted || generation != _contextGeneration) return;

      setState(() {
        _sending = false;
        _messages.remove(userMsg);
      });
      if (_controller.text.isEmpty) {
        _controller.text = text;
        _voiceUsed = inputMode == 'speech';
      }
      final error = ErrorHandlerService.handle(e);
      final message = switch (error.code) {
        'AI_TIMEOUT' || 'TIMEOUT' =>
          'AI took too long to respond. Your message is kept; please try again.',
        'AI_BUSY' || 'AI_QUEUE_FULL' =>
          'AI is handling other requests. Your message is kept; try again shortly.',
        'AI_PROVIDER_QUOTA' || 'AI_QUOTA_EXCEEDED' || 'RATE_LIMITED' =>
          'AI usage limit reached. Your message is kept; try again later.',
        'CONNECTION_ERROR' =>
          'Cannot reach the AI service. Your message is kept; check your connection and try again.',
        'AI_NOT_CONFIGURED' => 'AI is not configured on the server yet.',
        'AI_UPSTREAM_ERROR' ||
        'AI_EMPTY_RESPONSE' ||
        'AI_INCOMPLETE_RESPONSE' ||
        'AI_RESPONSE_TOO_LARGE' =>
          'AI could not answer. Your message is kept; please retry.',
        _ =>
          error.statusCode != null &&
                  error.statusCode! >= 500 &&
                  !(error.code?.startsWith('AI_') ?? false)
              ? 'AI could not answer right now. Your message is kept; please retry.'
              : error.message,
      };
      AppToast.showError(context, message);
    }
  }

  Future<void> _openHistory() async {
    if (_sending || _loading) return;
    final generation = ++_contextGeneration;
    final actorId = ref.read(authProvider).valueOrNull?.user?.id;
    setState(() => _loading = true);
    final repository = ref.read(chatbotRepositoryProvider);
    try {
      final threads = (await repository.getThreads())
          .where(
            (thread) =>
                thread.childId == _clinicalChildId &&
                thread.parentId == actorId,
          )
          .toList();
      if (!mounted || generation != _contextGeneration) return;
      final selected = await showDialog<ChatThreadModel>(
        context: context,
        builder: (context) => SimpleDialog(
          title: const Text('Conversation history'),
          children: [
            if (threads.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text('No saved conversations.'),
              ),
            for (final thread in threads)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(context, thread),
                child: Text(
                  '${thread.title ?? 'Child chat'} · ${thread.createdAt.toLocal().toString().split('.').first} · ${thread.isActive ? 'Current' : 'Archived'}',
                ),
              ),
          ],
        ),
      );
      if (selected == null || !mounted || generation != _contextGeneration)
        return;
      final messages = await repository.getMessages(selected.id);
      if (!mounted || generation != _contextGeneration) return;
      setState(() {
        _threadId = selected.id;
        _closed = !selected.isActive;
        _messages
          ..clear()
          ..addAll(messages);
        _providerNote = _closed
            ? 'Archived conversation. Open the current conversation to send a message.'
            : 'AI availability is checked for each request';
      });
      _scrollToBottom(force: true);
    } catch (error) {
      if (mounted && generation == _contextGeneration)
        AppToast.showError(context, ErrorHandlerService.handle(error).message);
    } finally {
      if (mounted && generation == _contextGeneration)
        setState(() => _loading = false);
    }
  }

  Future<void> _newConversation() async {
    if (_sending || _loading || _threadId == null) return;
    if (_closed) {
      await _init();
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Start a new conversation?'),
        content: const Text(
          'The current conversation will be kept in history. The new conversation starts without its previous messages.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Start new'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await ref.read(chatbotRepositoryProvider).closeThread(_threadId!);
      if (mounted) await _init();
    } catch (error) {
      if (mounted)
        AppToast.showError(context, ErrorHandlerService.handle(error).message);
    }
  }

  Future<void> _changeChild() async {
    if (_sending || _loading) return;
    final generation = ++_contextGeneration;
    await ref.read(voiceInputProvider).cancel();
    if (!mounted) return;
    _nameController.clear();
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Open another child'),
        content: TextField(
          controller: _nameController,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Full child name'),
          onSubmitted: (value) => Navigator.pop(dialogContext, value.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () =>
                Navigator.pop(dialogContext, _nameController.text.trim()),
            child: const Text('Open'),
          ),
        ],
      ),
    );
    if (!mounted ||
        generation != _contextGeneration ||
        name == null ||
        name.isEmpty)
      return;
    setState(() => _loading = true);
    try {
      final child = await ref
          .read(chatbotRepositoryProvider)
          .resolveChildName(name);
      if (!mounted || generation != _contextGeneration) return;
      final childId = child['child_id'] as String;
      final repository = ref.read(chatbotRepositoryProvider);
      final thread = await repository.getOrCreateThread(childId: childId);
      final messages = await repository.getMessages(thread.id);
      if (!mounted || generation != _contextGeneration) return;
      setState(() {
        if (thread.id != _threadId) {
          _clinicalChildId = childId;
          _threadId = thread.id;
          _closed = !thread.isActive;
          _messages
            ..clear()
            ..addAll(messages);
          _controller.clear();
          _voiceUsed = false;
        }
        _childName = child['child_name'] as String;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || generation != _contextGeneration) return;
      setState(() => _loading = false);
      AppToast.showError(context, _loadError(ErrorHandlerService.handle(e)));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _voice?.cancel(notify: false);
    _controller.dispose();
    _scrollCtrl.dispose();
    _nameController.dispose();

    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed)
      unawaited(_voice?.cancel() ?? Future.value());
  }

  Future<void> _toggleVoice() async {
    final voice = ref.read(voiceInputProvider);
    _voice = voice;
    if (voice.listening) {
      await voice.stop();
      return;
    }
    if (_sending || _loading || _error != null) return;
    final before = _controller.value;
    final actor = ref.read(authProvider).valueOrNull?.user?.id;
    await voice.start(
      onTranscript: (words) {
        if (!mounted || ref.read(authProvider).valueOrNull?.user?.id != actor)
          return;
        _controller.value = insertDictation(before, words);
        _voiceUsed = true;
      },
      onFailure: (message) {
        if (mounted) AppToast.showError(context, message);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(authProvider, (previous, next) {
      final old = previous?.valueOrNull?.user?.id;
      if (old != null && old != next.valueOrNull?.user?.id) {
        ++_contextGeneration;
        _voice?.cancel();
        _controller.clear();
        _nameController.clear();
        setState(() {
          _messages.clear();
          _threadId = null;
          _clinicalChildId = null;
          _voiceUsed = false;
          _voiceEnabled = false;
        });
        Future.microtask(() {
          if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
        });
      }
    });
    return LayoutBuilder(
      builder: (context, constraints) {
        // Responsive breakpoints
        final isMobile = constraints.maxWidth < 600;

        // Responsive values
        final titleFontSize = isMobile ? 18.0 : 20.0;
        final badgeFontSize = isMobile ? 11.0 : 12.0;
        final horizontalPadding = isMobile ? 16.0 : 24.0;

        Widget chatBody = Column(
          children: [
            if (_childName != null &&
                _childName!.isNotEmpty &&
                _threadId != null)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Column(
                  children: [
                    Text(
                      _childName!,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    if (widget.clinical)
                      TextButton(
                        onPressed: _sending || _loading ? null : _changeChild,
                        child: const Text('Change child'),
                      ),
                    Text(
                      widget.clinical
                          ? 'Clinical support · Private conversation saved to your account'
                          : 'Caregiver support · Published plans and shared progress',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    if (_providerNote != null)
                      Text(
                        _providerNote!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.textSecondary,
                        ),
                      ),
                  ],
                ),
              ),
            if (_loading)
              const Expanded(child: Center(child: CircularProgressIndicator()))
            else if (_error != null || _needsName)
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _error ?? 'Enter the child\'s name to start chat',
                            textAlign: TextAlign.center,
                          ),
                          if (_needsName)
                            Padding(
                              padding: const EdgeInsets.only(top: 16),
                              child: TextField(
                                controller: _nameController,
                                decoration: const InputDecoration(
                                  labelText: 'Child name',
                                ),
                                onSubmitted: (_) => _init(),
                              ),
                            ),
                          const SizedBox(height: 16),
                          FilledButton(
                            onPressed: _init,
                            child: Text(
                              _needsName ? 'Open child chat' : 'Retry',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              )
            else
              Expanded(
                child: _messages.isEmpty && !_sending
                    ? _buildWelcome(isMobile: isMobile)
                    : ListView.builder(
                        controller: _scrollCtrl,
                        padding: EdgeInsets.fromLTRB(
                          horizontalPadding,
                          16,
                          horizontalPadding,
                          8,
                        ),
                        itemCount: _messages.length + (_sending ? 1 : 0),
                        itemBuilder: (_, i) {
                          if (_sending && i == _messages.length) {
                            return const _TypingBubble();
                          }

                          return _MessageBubble(message: _messages[i]);
                        },
                      ),
              ),

            if (_threadId != null &&
                !_closed &&
                !_loading &&
                _error == null &&
                !_needsName)
              _buildInput(isMobile: isMobile),
          ],
        );

        // Center content on tablet and desktop
        if (!isMobile) {
          chatBody = Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: chatBody,
            ),
          );
        }

        return Scaffold(
          backgroundColor: AppColors.background,

          // Prevent keyboard overflow
          resizeToAvoidBottomInset: true,

          appBar: AppBar(
            title: Text(
              'NaiviSense AI',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: titleFontSize,
              ),
            ),
            backgroundColor: AppColors.parentGradient.colors.last,
            foregroundColor: Colors.white,
            elevation: 0,
            actions: [
              IconButton(
                tooltip: 'Conversation history',
                onPressed: _sending || _loading ? null : _openHistory,
                icon: const Icon(Icons.history),
              ),
              IconButton(
                tooltip: _closed
                    ? 'Open current conversation'
                    : 'New conversation',
                onPressed: _sending || _loading ? null : _newConversation,
                icon: const Icon(Icons.add_comment_outlined),
              ),
              Padding(
                padding: EdgeInsets.only(right: isMobile ? 12 : 16),
                child: Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: isMobile ? 10 : 12,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'AI Chat',
                    style: TextStyle(
                      fontSize: badgeFontSize,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),

          body: SafeArea(child: chatBody),
        );
      },
    );
  }

  Widget _buildWelcome({required bool isMobile}) {
    final iconSize = isMobile ? 40.0 : 50.0;
    final titleSize = isMobile ? 20.0 : 24.0;
    final descSize = isMobile ? 14.0 : 15.0;
    final padding = isMobile ? 32.0 : 48.0;

    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(padding),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 500),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: EdgeInsets.all(isMobile ? 20 : 24),
                decoration: BoxDecoration(
                  color: AppColors.primaryBlue.withValues(alpha: 0.08),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.auto_awesome,
                  size: iconSize,
                  color: AppColors.primaryBlue,
                ),
              ),

              const SizedBox(height: 20),

              Text(
                'Hello! I\'m NaiviSense AI',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: titleSize,
                  fontWeight: FontWeight.w700,
                ),
              ),

              const SizedBox(height: 8),

              Text(
                widget.clinical
                    ? 'Review this child\'s assessments, sessions and plans. Suggestions require clinician review.'
                    : 'Ask about your child\'s published home activities, diet plan and reported progress.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: descSize,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInput({required bool isMobile}) {
    final voice = ref.watch(voiceInputProvider);
    _voice = voice;
    const sendButtonSize = 48.0;
    final iconSize = isMobile ? 20.0 : 22.0;

    return Container(
      padding: EdgeInsets.fromLTRB(
        isMobile ? 16 : 24,
        8,
        isMobile ? 16 : 24,
        16,
      ),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.divider)),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _controller,
                readOnly: _sending || voice.listening || voice.busy,
                maxLines: 4,
                minLines: 1,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.send,
                decoration: InputDecoration(
                  hintText: voice.listening
                      ? 'Listening… tap Stop when done'
                      : 'Ask something...',
                  helperText: _voiceEnabled
                      ? (voice.listening
                            ? 'Listening · Stop, then review before sending'
                            : 'Voice uses your device speech service. Review before sending.')
                      : null,
                  helperMaxLines: 2,
                  hintStyle: const TextStyle(color: AppColors.textSecondary),
                  filled: true,
                  fillColor: AppColors.background,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(22),
                    borderSide: BorderSide.none,
                  ),
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: isMobile ? 16 : 18,
                    vertical: isMobile ? 10 : 12,
                  ),
                ),
                onSubmitted: (_) => _send(),
              ),
            ),

            const SizedBox(width: 8),

            if (_voiceEnabled)
              IconButton(
                tooltip: voice.listening
                    ? 'Stop voice input'
                    : 'Start voice input',
                onPressed: _sending || _loading || voice.busy || _error != null
                    ? null
                    : _toggleVoice,
                icon: Icon(
                  voice.listening ? Icons.stop_circle_outlined : Icons.mic_none,
                  color: voice.listening ? Colors.red : AppColors.primaryBlue,
                ),
              ),
            IconButton.filled(
              tooltip: 'Send message',
              onPressed: _sending || voice.listening || voice.busy
                  ? null
                  : _send,
              constraints: BoxConstraints.tightFor(
                width: sendButtonSize,
                height: sendButtonSize,
              ),
              icon: Icon(Icons.send_rounded, size: iconSize),
            ),
          ],
        ),
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  final ChatMessageModel message;

  const _MessageBubble({required this.message});

  @override
  Widget build(BuildContext context) {
    final isUser = message.isUser;

    final screenWidth = MediaQuery.of(context).size.width;

    // Responsive breakpoints
    final isMobile = screenWidth < 600;
    final isTablet = screenWidth >= 600 && screenWidth < 1024;

    // Responsive bubble widths
    final maxBubbleWidth = isMobile
        ? screenWidth * 0.78
        : isTablet
        ? screenWidth * 0.65
        : 600.0;

    // Responsive spacing
    final horizontalPadding = isMobile ? 14.0 : 16.0;
    final verticalPadding = isMobile ? 10.0 : 12.0;
    final marginBottom = isMobile ? 12.0 : 16.0;
    final textFontSize = isMobile ? 14.0 : 15.0;

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: EdgeInsets.only(bottom: marginBottom),

        constraints: BoxConstraints(maxWidth: maxBubbleWidth),

        padding: EdgeInsets.symmetric(
          horizontal: horizontalPadding,
          vertical: verticalPadding,
        ),

        decoration: BoxDecoration(
          color: isUser ? AppColors.primaryBlue : AppColors.surface,

          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(18),
            topRight: const Radius.circular(18),

            bottomLeft: isUser
                ? const Radius.circular(18)
                : const Radius.circular(4),

            bottomRight: isUser
                ? const Radius.circular(4)
                : const Radius.circular(18),
          ),

          border: isUser ? null : Border.all(color: AppColors.divider),
        ),

        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            SelectableText(
              message.content,

              style: TextStyle(
                fontSize: textFontSize,
                height: 1.5,
                color: isUser ? Colors.white : AppColors.textPrimary,
              ),
            ),
            if (!isUser && message.contextSources.isNotEmpty)
              Material(
                color: AppColors.surface,
                child: ExpansionTile(
                  key: PageStorageKey(
                    'chat-sources/${message.threadId}/${message.id}',
                  ),
                  tilePadding: EdgeInsets.zero,
                  title: const Text(
                    'Records supplied to AI',
                    style: TextStyle(fontSize: 12),
                  ),
                  children: message.contextSources
                      .map(
                        (s) => Align(
                          alignment: Alignment.centerLeft,
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(
                              s,
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
            if (!isUser && message.notice != null)
              Text(
                message.notice!,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _TypingBubble extends StatelessWidget {
  const _TypingBubble();

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;

    // Responsive breakpoints
    final isMobile = screenWidth < 600;
    final isTablet = screenWidth >= 600 && screenWidth < 1024;

    // Responsive sizing
    final horizontalPadding = isMobile ? 14.0 : 16.0;
    final verticalPadding = isMobile ? 12.0 : 14.0;
    final marginBottom = isMobile ? 12.0 : 16.0;
    final dotSpacing = isMobile ? 4.0 : 6.0;

    // Match message bubble width behavior
    final maxBubbleWidth = isMobile
        ? screenWidth * 0.78
        : isTablet
        ? screenWidth * 0.65
        : 600.0;

    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxBubbleWidth),
        child: Container(
          margin: EdgeInsets.only(bottom: marginBottom),
          padding: EdgeInsets.symmetric(
            horizontal: horizontalPadding,
            vertical: verticalPadding,
          ),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(18),
              topRight: Radius.circular(18),
              bottomRight: Radius.circular(18),
              bottomLeft: Radius.circular(4),
            ),
            border: Border.all(color: AppColors.divider),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const _Dot(delay: 0),
              SizedBox(width: dotSpacing),
              const _Dot(delay: 150),
              SizedBox(width: dotSpacing),
              const _Dot(delay: 300),
            ],
          ),
        ),
      ),
    );
  }
}

class _Dot extends StatefulWidget {
  final int delay;

  const _Dot({required this.delay});

  @override
  State<_Dot> createState() => _DotState();
}

class _DotState extends State<_Dot> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _anim;

  @override
  void initState() {
    super.initState();

    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );

    Future.delayed(Duration(milliseconds: widget.delay), () {
      if (mounted) {
        _ctrl.repeat(reverse: true);
      }
    });

    _anim = Tween<double>(begin: 0.3, end: 1.0).animate(_ctrl);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;

    // Responsive dot size
    final dotSize = screenWidth < 600 ? 8.0 : 10.0;

    return AnimatedBuilder(
      animation: _anim,
      builder: (_, __) {
        return Opacity(
          opacity: _anim.value,
          child: Container(
            width: dotSize,
            height: dotSize,
            decoration: const BoxDecoration(
              color: AppColors.textSecondary,
              shape: BoxShape.circle,
            ),
          ),
        );
      },
    );
  }
}
