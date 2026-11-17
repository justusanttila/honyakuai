import 'package:conversation_ui/conversation_ui.dart';
import 'package:flutter/widgets.dart';

/// Moves a sent message to the top of the chat and keeps it there while the
/// reply comes in below it, as ChapterAI does.
///
/// While a reply is on its way the view reserves space after the transcript
/// ([reserveFor]), so the sent message can sit at the top even when nothing
/// has been written below it yet, and stops following new content to the
/// bottom ([behaviorFor]), which would fight the pin. The space is given up
/// when the reply ends, or once the reader drags the list away from its end.
mixin PinSentMessage<T extends StatefulWidget> on State<T> {
  /// Where the sent message is pinned: a fraction of the viewport height
  /// from its top.
  static const alignment = 0.02;

  ConversationController get pinController;

  bool _pinned = false;
  bool _draggedSincePinned = false;

  /// Call after sending. [lastUserItemId] is read after the next frames, once
  /// the sent message is in the list.
  void pinSentMessage(String? Function() lastUserItemId) {
    setState(() {
      _pinned = true;
      _draggedSincePinned = false;
    });
    _scrollToSent(lastUserItemId, 6);
  }

  void _scrollToSent(String? Function() lastUserItemId, int retries) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final id = lastUserItemId();
      if (id == null) return;
      pinController.scrollToItem(id, alignment: alignment).then((done) {
        if (!done && retries > 0 && mounted) {
          _scrollToSent(lastUserItemId, retries - 1);
        }
      });
    });
  }

  /// Whether to reserve space for the pin now: only while a reply is coming.
  bool reserveFor({required bool busy}) => _pinned && busy;

  ConversationBehavior behaviorFor({required bool busy}) {
    final pinning = reserveFor(busy: busy);
    return ConversationBehavior(
      followAppendedItemsWhenNearBottom: !pinning,
      followStreamingWhenNearBottom: !pinning,
    );
  }

  /// Wrap the chat with this, to notice the reader dragging the list.
  Widget pinScrollListener({required Widget child}) =>
      NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification is ScrollUpdateNotification &&
              notification.dragDetails != null) {
            _draggedSincePinned = true;
          }
          return false;
        },
        child: child,
      );

  /// Pass as the chat's `onNearBottomChanged`. Sending moves the end away
  /// from the scroll position until the scroll lands, so only a drag by the
  /// reader drops the reserved space.
  void onPinNearBottomChanged(bool nearBottom) {
    if (nearBottom || !_pinned || !_draggedSincePinned) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _pinned) setState(() => _pinned = false);
    });
  }
}
