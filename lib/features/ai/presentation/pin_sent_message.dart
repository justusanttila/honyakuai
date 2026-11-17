import 'package:conversation_ui/conversation_ui.dart';
import 'package:flutter/widgets.dart';

/// Moves a sent message to the top of the chat and keeps it there while the
/// reply comes in below it, as ChapterAI does.
///
/// The view reserves space after the transcript ([reserveFor]), so the sent
/// message can sit at the top even when little has been written below it,
/// and never follows new content to the bottom on its own ([behaviorFor]):
/// the reply grows below the message and the view stays put, also when the
/// reply ends. The space is given up once the reader drags the list away
/// from its end, or a new message is pinned in its place.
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

  /// Whether to reserve space for the pin. It is kept after the reply ends,
  /// since dropping it under a short reply would move the view.
  bool reserveFor({required bool busy}) => _pinned;

  /// Nothing scrolls to the bottom by itself, during or after a reply.
  ConversationBehavior behaviorFor({required bool busy}) =>
      const ConversationBehavior(
        followStreamingWhenNearBottom: false,
        releaseReserveWhenStreamEnds: false,
      );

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
