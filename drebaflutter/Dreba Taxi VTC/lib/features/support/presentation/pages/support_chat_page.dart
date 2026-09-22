import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/services/firestore_service.dart';
import '../../../../core/services/session_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/haptic_feedback_helper.dart';
import '../../../../core/utils/support_thread_identity.dart';

/// Page de chat support intégré — messagerie avec l'équipe Dréba
class SupportChatPage extends StatefulWidget {
  const SupportChatPage({super.key});

  @override
  State<SupportChatPage> createState() => _SupportChatPageState();
}

class _SupportChatPageState extends State<SupportChatPage> {
  final _firestore = FirestoreService();
  final _messageController = TextEditingController();
  final _scrollController = ScrollController();
  SupportThreadIdentity? _identity;
  bool _isLoading = true;
  bool _isSending = false;
  int _lastMessageCount = 0;
  bool _markedRead = false;

  @override
  void initState() {
    super.initState();
    _loadUser();
  }

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadUser() async {
    final identity = SupportThreadIdentity.resolve(
      driverId: await SessionService.getDriverId(),
      driverName: await SessionService.getDriverName(),
      driverPhone: await SessionService.getDriverPhoneE164(),
      clientId: await SessionService.getClientId(),
      clientName: await SessionService.getClientName(),
      clientPhone: await SessionService.getClientPhoneE164(),
    );
    if (!mounted) return;
    setState(() {
      _identity = identity;
      _isLoading = false;
    });
    if (identity != null) {
      await _markRead();
    }
  }

  Future<void> _markRead() async {
    final id = _identity?.threadId;
    if (id == null) return;
    try {
      await _firestore.markSupportThreadReadByUser(id);
      _markedRead = true;
    } catch (_) {}
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  void _onMessagesUpdated(List<Map<String, dynamic>> messages) {
    if (messages.length == _lastMessageCount) return;
    _lastMessageCount = messages.length;
    if (messages.isEmpty) return;
    _scrollToBottom();
    if (_markedRead) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _markRead();
      });
    }
  }

  Future<void> _sendMessage() async {
    final text = _messageController.text.trim();
    final identity = _identity;
    if (text.isEmpty || identity == null || _isSending) return;
    if (!mounted) return;

    HapticFeedbackHelper.medium();
    setState(() => _isSending = true);
    _messageController.clear();

    try {
      await _firestore.sendSupportMessage(
        userId: identity.threadId,
        userRole: identity.userRole,
        text: text,
        userName: identity.userName,
        userPhone: identity.userPhone,
        clientId: identity.clientId,
        driverId: identity.driverId,
      );
      if (mounted) _scrollToBottom();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Erreur d\'envoi. Réessayez.'),
            backgroundColor: AppTheme.errorRed,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        appBar: AppBar(title: const Text('Support')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    final identity = _identity;
    if (identity == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Support')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline, size: 64, color: AppTheme.grey400),
                const SizedBox(height: 16),
                Text(
                  'Connectez-vous pour accéder au support',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.poppins(color: AppTheme.grey600),
                ),
                const SizedBox(height: 24),
                TextButton(
                  onPressed: () {
                    HapticFeedbackHelper.light();
                    context.pop();
                  },
                  child: const Text('Retour'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppTheme.grey50,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Support Dréba',
              style: GoogleFonts.poppins(
                fontWeight: FontWeight.w700,
                color: AppTheme.primaryBlack,
              ),
            ),
            Text(
              'Réponse en direct de l\'équipe',
              style: GoogleFonts.poppins(
                fontSize: 12,
                fontWeight: FontWeight.w400,
                color: AppTheme.grey600,
              ),
            ),
          ],
        ),
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            HapticFeedbackHelper.light();
            context.pop();
          },
        ),
      ),
      body: Column(
        children: [
          StreamBuilder<Map<String, dynamic>?>(
            stream: _firestore.watchSupportThread(identity.threadId),
            builder: (context, snapshot) {
              final status = (snapshot.data?['status'] as String?)?.trim();
              if (status != 'closed') return const SizedBox.shrink();
              return Container(
                width: double.infinity,
                color: const Color(0xFFFFF7ED),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Text(
                  'Cette conversation est clôturée. Un nouveau message la rouvre.',
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    color: AppTheme.grey700,
                  ),
                ),
              );
            },
          ),
          Expanded(
            child: StreamBuilder<List<Map<String, dynamic>>>(
              stream: _firestore.watchSupportMessages(identity.threadId),
              builder: (context, snapshot) {
                final messages = snapshot.data ?? [];
                _onMessagesUpdated(messages);
                if (messages.isEmpty && !snapshot.hasError) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.support_agent,
                            size: 64,
                            color: AppTheme.primaryOrange.withOpacity(0.6),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'Une question ? Écrivez-nous !',
                            style: GoogleFonts.poppins(
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.primaryBlack,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Notre équipe vous répondra dans les plus brefs délais.',
                            style: GoogleFonts.poppins(
                              fontSize: 14,
                              color: AppTheme.grey600,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  );
                }
                return ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.all(16),
                  itemCount: messages.length,
                  itemBuilder: (context, index) {
                    final m = messages[index];
                    final isFromUser = m['isFromUser'] == true;
                    return RepaintBoundary(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Align(
                          alignment: isFromUser
                              ? Alignment.centerRight
                              : Alignment.centerLeft,
                          child: Container(
                            constraints: BoxConstraints(
                              maxWidth: MediaQuery.of(context).size.width * 0.8,
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: isFromUser
                                  ? AppTheme.primaryOrange
                                  : Colors.white,
                              borderRadius: BorderRadius.only(
                                topLeft: const Radius.circular(16),
                                topRight: const Radius.circular(16),
                                bottomLeft: Radius.circular(isFromUser ? 16 : 4),
                                bottomRight: Radius.circular(isFromUser ? 4 : 16),
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.06),
                                  blurRadius: 8,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (!isFromUser)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 4),
                                    child: Text(
                                      'Équipe Dréba',
                                      style: GoogleFonts.poppins(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: AppTheme.primaryOrange,
                                      ),
                                    ),
                                  ),
                                Text(
                                  (m['text'] ?? '').toString(),
                                  style: GoogleFonts.poppins(
                                    fontSize: 15,
                                    color: isFromUser
                                        ? Colors.white
                                        : AppTheme.primaryBlack,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  _formatTime(m['createdAt']),
                                  style: GoogleFonts.poppins(
                                    fontSize: 11,
                                    color: isFromUser
                                        ? Colors.white70
                                        : AppTheme.grey500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          Container(
            padding: EdgeInsets.only(
              left: 16,
              right: 16,
              top: 12,
              bottom: 16 + MediaQuery.of(context).padding.bottom,
            ),
            color: Colors.white,
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _messageController,
                    maxLines: null,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      hintText: 'Votre message...',
                      hintStyle: GoogleFonts.poppins(
                        fontSize: 15,
                        color: AppTheme.grey500,
                      ),
                      filled: true,
                      fillColor: AppTheme.grey100,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 12,
                      ),
                    ),
                    onSubmitted: (_) => _sendMessage(),
                  ),
                ),
                const SizedBox(width: 12),
                Material(
                  color: AppTheme.primaryOrange,
                  borderRadius: BorderRadius.circular(24),
                  child: InkWell(
                    onTap: _isSending ? null : _sendMessage,
                    borderRadius: BorderRadius.circular(24),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      child: _isSending
                          ? const SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                valueColor:
                                    AlwaysStoppedAnimation<Color>(Colors.white),
                              ),
                            )
                          : const Icon(
                              Icons.send_rounded,
                              color: Colors.white,
                              size: 24,
                            ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _formatTime(dynamic timestamp) {
    if (timestamp == null) return '…';
    DateTime dt;
    if (timestamp is DateTime) {
      dt = timestamp;
    } else {
      return '';
    }
    final now = DateTime.now();
    if (dt.day == now.day && dt.month == now.month && dt.year == now.year) {
      return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    }
    return '${dt.day}/${dt.month} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }
}
