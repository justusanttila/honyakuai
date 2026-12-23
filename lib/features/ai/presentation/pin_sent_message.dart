import 'package:conversation_ui/conversation_ui.dart';
import 'package:flutter/widgets.dart';

/// Moves a sent message to the top of the chat and keeps it there while the
/// reply comes in below it, as ChapterAI does.
///
/// The view reserves space after the transcript ([reserveFor]), so the sent
/// message can sit at the top even when little has been written below it,
/// and never follows new content to the bottom on its own ([behaviorFor]):
/// the reply grows below the message and the view stays put, also when the
/// reply ends. The space stays until a new message is pinned in its place,
/// also when the reader scrolls up: taking it away would move the list
/// under their finger and keep them from scrolling back to where they were.
mixin PinSentMessage<T extends StatefulWidget> on State<T> {
  /// Where the sent message is pinned: a fraction of the viewport height
  /// from its top.
  static const alignment = 0.02;

  ConversationController get pinController;

  bool _pinned = false;

  /// Call after sending. [lastUserItemId] is read after the next frames, once
  /// the sent message is in the list.
  void pinSentMessage(String? Function() lastUserItemId) {
    setState(() => _pinned = true);
    _scrollToSent(lastUserItemId, 6);
  }

  /// Call when another chat takes the place of this one: nothing in it was
  /// just sent, so it opens without the reserved space.
  void unpinSentMessage() => _pinned = false;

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
}
