import 'dart:async';
import 'package:flutter/material.dart';
import '/backend/supabase/supabase.dart';
import 'support_chat_thread.dart';

/// A small round entry point; opening it never replaces the current page.
class SupportChatButton extends StatefulWidget {
  const SupportChatButton({super.key, this.loadUnreadCount});

  /// Injectable loader for isolated tests; production always uses the guarded RPC.
  final Future<int> Function()? loadUnreadCount;

  @override
  State<SupportChatButton> createState() => _SupportChatButtonState();
}

class _SupportChatButtonState extends State<SupportChatButton> {
  Timer? _timer;
  int _unread = 0;
  bool _fetching = false;
  bool _chatOpen = false;

  @override
  void initState() {
    super.initState();
    _refreshUnread();
    _timer =
        Timer.periodic(const Duration(seconds: 4), (_) => _refreshUnread());
  }

  Future<void> _refreshUnread() async {
    if (_fetching || _chatOpen) return;
    _fetching = true;
    try {
      final count = widget.loadUnreadCount != null
          ? await widget.loadUnreadCount!()
          : ((await SupaFlow.client.rpc('support_chat_unread_count')) as num)
              .toInt();
      if (mounted && !_chatOpen) setState(() => _unread = count);
    } catch (error) {
      // Preserve the last known count on a network error; never fake a zero.
      debugPrint('Support unread count unavailable (${error.runtimeType})');
    } finally {
      _fetching = false;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _openChat() async {
    if (_chatOpen) return;
    _chatOpen = true;
    try {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: Colors.transparent,
        builder: (sheetContext) => Padding(
          padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(sheetContext).bottom),
          child: FractionallySizedBox(
            heightFactor: 0.82,
            child: ClipRRect(
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(22)),
              child: SupportChatThread(
                onClose: () => Navigator.pop(sheetContext),
                onMessagesRead: () {
                  if (mounted) setState(() => _unread = 0);
                },
              ),
            ),
          ),
        ),
      );
    } finally {
      _chatOpen = false;
      if (mounted) _refreshUnread();
    }
  }

  @override
  Widget build(BuildContext context) => Tooltip(
        message: _unread > 0
            ? 'Service client : $_unread messages non lus'
            : 'Contacter le service client',
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Material(
              elevation: 5,
              color: Colors.white,
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: _openChat,
                child: Image.asset(
                  'assets/images/support_chat_icon.png',
                  width: 44,
                  height: 44,
                  fit: BoxFit.cover,
                  semanticLabel: 'Contacter le service client',
                ),
              ),
            ),
            if (_unread > 0)
              Positioned(
                top: -5,
                right: -5,
                child: IgnorePointer(
                  child: Semantics(
                    label: '$_unread messages non lus',
                    child: Container(
                      key: const ValueKey('support-unread-badge'),
                      constraints:
                          const BoxConstraints(minWidth: 21, minHeight: 21),
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: const Color(0xFF16A34A),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                      child: Text(
                        _unread > 99 ? '99+' : '$_unread',
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
}
