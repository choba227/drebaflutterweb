import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/firestore_service.dart';
import '../theme/app_theme.dart';

class RideChatIdentity {
  const RideChatIdentity({
    required this.role,
    required this.id,
    required this.name,
    this.phone,
  });

  final String role; // client | driver
  final String id;
  final String name;
  final String? phone;
}

Future<void> showRideChatSheet({
  required BuildContext context,
  required String bookingId,
  required RideChatIdentity currentUser,
  required String counterpartName,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _RideChatSheet(
      bookingId: bookingId,
      currentUser: currentUser,
      counterpartName: counterpartName,
    ),
  );
}

class _RideChatSheet extends StatefulWidget {
  const _RideChatSheet({
    required this.bookingId,
    required this.currentUser,
    required this.counterpartName,
  });

  final String bookingId;
  final RideChatIdentity currentUser;
  final String counterpartName;

  @override
  State<_RideChatSheet> createState() => _RideChatSheetState();
}

class _RideChatSheetState extends State<_RideChatSheet> {
  final _firestore = FirestoreService();
  final _textController = TextEditingController();
  final _scrollController = ScrollController();
  bool _isSending = false;

  @override
  void dispose() {
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _sendMessage() async {
    final text = _textController.text.trim();
    if (text.isEmpty || _isSending) return;
    await _sendText(text);
  }

  Future<void> _sendQuickMessage(String text) async {
    if (_isSending) return;
    await _sendText(text);
  }

  Future<void> _sendText(String text) async {
    if (text.isEmpty || _isSending) return;

    setState(() => _isSending = true);
    _textController.clear();
    try {
      await _firestore.sendRideChatMessage(
        bookingId: widget.bookingId,
        senderRole: widget.currentUser.role,
        senderId: widget.currentUser.id,
        senderName: widget.currentUser.name,
        senderPhone: widget.currentUser.phone,
        text: text,
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Envoi impossible. Vérifiez votre connexion.'),
          backgroundColor: AppTheme.errorRed,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  List<String> get _quickMessages {
    if (widget.currentUser.role == 'driver') {
      return const [
        'J\'arrive',
        'Je suis devant',
        'Je suis en route',
        'Petit retard, j\'arrive bientôt',
        'Pouvez-vous descendre ?',
      ];
    }
    return const [
      'J\'arrive',
      'Je suis devant',
      'Merci, j\'attends',
      'Où êtes-vous ?',
      'Je suis en retard de 2 min',
    ];
  }

  void _scrollToBottom() {
    if (!_scrollController.hasClients) return;
    _scrollController.animateTo(
      _scrollController.position.maxScrollExtent,
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sheetBg = isDark ? AppTheme.darkSurface : Colors.white;
    final borderColor = isDark ? AppTheme.darkBorder : AppTheme.grey200;
    final secondaryColor =
        isDark ? AppTheme.darkTextSecondary : AppTheme.grey600;

    return SafeArea(
      top: false,
      child: Align(
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Container(
            height: MediaQuery.of(context).size.height * 0.76,
            margin: EdgeInsets.only(bottom: bottomInset),
            decoration: BoxDecoration(
              color: sheetBg,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(30),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.28 : 0.14),
                  blurRadius: 24,
                  offset: const Offset(0, -6),
                ),
              ],
            ),
            child: Column(
              children: [
                const SizedBox(height: 12),
                Container(
                  width: 46,
                  height: 4,
                  decoration: BoxDecoration(
                    color: borderColor,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 14, 10, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Messagerie course',
                              style: GoogleFonts.poppins(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              widget.counterpartName,
                              style: GoogleFonts.poppins(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: secondaryColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: borderColor),
            Expanded(
              child: StreamBuilder<List<Map<String, dynamic>>>(
                stream: _firestore.watchRideChatMessages(widget.bookingId),
                builder: (context, snapshot) {
                  final messages = snapshot.data ?? [];
                  if (messages.isNotEmpty) {
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      _scrollToBottom();
                    });
                  }
                  if (messages.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          'Commencez la conversation avec ${widget.counterpartName}.',
                          textAlign: TextAlign.center,
                          style: GoogleFonts.poppins(
                            fontSize: 14,
                            color: isDark
                                ? AppTheme.darkTextSecondary
                                : AppTheme.grey600,
                          ),
                        ),
                      ),
                    );
                  }
                  return ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
                    itemCount: messages.length,
                    itemBuilder: (context, index) {
                      final message = messages[index];
                      final senderRole =
                          (message['senderRole'] ?? '').toString();
                      final senderId = (message['senderId'] ?? '').toString();
                      final isMine = senderRole == widget.currentUser.role &&
                          senderId == widget.currentUser.id;
                      final text = (message['text'] ?? '').toString();
                      final createdAt = message['createdAt'];
                      final time = _formatTime(createdAt);
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Align(
                          alignment: isMine
                              ? Alignment.centerRight
                              : Alignment.centerLeft,
                          child: Container(
                            constraints: BoxConstraints(
                              maxWidth:
                                  MediaQuery.of(context).size.width * 0.75,
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: isMine
                                  ? AppTheme.primaryOrange
                                  : (isDark
                                      ? AppTheme.grey800
                                      : AppTheme.grey100),
                              borderRadius: BorderRadius.only(
                                topLeft: const Radius.circular(14),
                                topRight: const Radius.circular(14),
                                bottomLeft: Radius.circular(isMine ? 14 : 4),
                                bottomRight: Radius.circular(isMine ? 4 : 14),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  text,
                                  style: GoogleFonts.poppins(
                                    fontSize: 14,
                                    color: isMine
                                        ? Colors.white
                                        : Theme.of(context)
                                            .colorScheme
                                            .onSurface,
                                  ),
                                ),
                                if (time.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    time,
                                    style: GoogleFonts.poppins(
                                      fontSize: 10,
                                      color: isMine
                                          ? Colors.white70
                                          : (isDark
                                              ? AppTheme.darkTextTertiary
                                              : AppTheme.grey500),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 4),
                  child: SizedBox(
                    height: 38,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _quickMessages.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (context, index) {
                        final label = _quickMessages[index];
                        return ActionChip(
                          label: Text(
                            label,
                            style: GoogleFonts.poppins(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          onPressed: _isSending
                              ? null
                              : () => _sendQuickMessage(label),
                          backgroundColor: isDark
                              ? AppTheme.darkSurfaceContainer
                              : AppTheme.grey100,
                          side: BorderSide(color: borderColor),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    18,
                    8,
                    18,
                    14 + MediaQuery.of(context).padding.bottom,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _textController,
                          minLines: 1,
                          maxLines: 4,
                          textCapitalization: TextCapitalization.sentences,
                          decoration: InputDecoration(
                            hintText: 'Écrire un message...',
                            hintStyle: GoogleFonts.poppins(
                              fontSize: 14,
                              color: secondaryColor,
                            ),
                            filled: true,
                            fillColor: isDark
                                ? AppTheme.darkSurfaceContainer
                                : AppTheme.grey100,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide.none,
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                          ),
                          style: GoogleFonts.poppins(fontSize: 14),
                          onSubmitted: (_) => _sendMessage(),
                        ),
                      ),
                      const SizedBox(width: 10),
                      FilledButton(
                        onPressed: _isSending ? null : _sendMessage,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppTheme.primaryOrange,
                          foregroundColor: AppTheme.primaryBlack,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          padding: const EdgeInsets.all(14),
                          minimumSize: const Size(48, 48),
                        ),
                        child: _isSending
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppTheme.primaryBlack,
                                ),
                              )
                            : const Icon(Icons.send_rounded, size: 20),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _formatTime(dynamic timestamp) {
    if (timestamp is! DateTime) return '';
    return '${timestamp.hour.toString().padLeft(2, '0')}:${timestamp.minute.toString().padLeft(2, '0')}';
  }
}
