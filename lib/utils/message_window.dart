/// Pure sliding-window state for rendering a bounded slice of chat messages.
///
/// Only affects which bubbles are mounted in the UI so long conversations open
/// cleanly at the bottom without layout lag. Never alters [ChatProvider.messages]
/// or the outbound context payload sent to providers.
class MessageWindow {
  /// Number of trailing blocks displayed when a conversation is first opened.
  static const int initialCount = 10;

  /// Number of older or newer blocks shifted in per edge trigger.
  ///
  /// With [maxVisible] = 15, a step of 5 lets the first scroll-up peek 5 blocks
  /// back without dropping the live bottom yet, parses half as many Markdown
  /// ASTs per slide as a 10-block jump, and keeps 10 blocks of overlap so
  /// scroll anchoring stays stable.
  static const int pageStep = 5;

  /// Hard ceiling on simultaneously mounted message bubbles in the list.
  static const int maxVisible = 15;

  /// Inclusive start index in the full message list.
  final int start;

  /// Exclusive end index in the full message list.
  final int end;

  const MessageWindow({required this.start, required this.end});

  int get count => end > start ? end - start : 0;

  bool get isEmpty => count == 0;

  bool get hasOlder => start > 0;

  int get olderCount => start;

  bool hasNewer(int total) => end < total;

  int newerCount(int total) => total > end ? total - end : 0;

  bool contains(int index) => index >= start && index < end;

  /// Tail window showing up to [count] most recent blocks (defaults to 10).
  factory MessageWindow.tail(int total, {int count = initialCount}) {
    if (total <= 0) return const MessageWindow(start: 0, end: 0);
    final span = count.clamp(1, maxVisible);
    final s = total > span ? total - span : 0;
    return MessageWindow(start: s, end: total);
  }

  /// Head window starting at index 0 (used for Scroll to Top / View Chronicle).
  factory MessageWindow.head(int total, {int count = maxVisible}) {
    if (total <= 0) return const MessageWindow(start: 0, end: 0);
    final span = count.clamp(1, maxVisible);
    final e = total < span ? total : span;
    return MessageWindow(start: 0, end: e);
  }

  /// Window centered around [index] (used by In-Chat Find).
  factory MessageWindow.around(
    int index,
    int total, {
    int count = maxVisible,
  }) {
    if (total <= 0) return const MessageWindow(start: 0, end: 0);
    final target = index.clamp(0, total - 1);
    final span = total < count ? total : count;
    final half = span ~/ 2;
    final s = (target - half).clamp(0, total - span);
    return MessageWindow(start: s, end: s + span);
  }

  /// Shifts up toward older messages by [step], capped to [maxCount] visible.
  ///
  /// Returns the new window and [anchorIndex] (the prior top message, which
  /// stays inside the new window thanks to overlap so the viewport stays
  /// anchored). Returns null when already at index 0.
  ({MessageWindow window, int anchorIndex})? loadOlder(
    int total, {
    int step = pageStep,
    int maxCount = maxVisible,
  }) {
    if (start <= 0 || total <= 0) return null;
    final anchor = start.clamp(0, total - 1);
    final nextStart = (start - step).clamp(0, total);
    final nextEnd = (nextStart + maxCount).clamp(nextStart, total);
    return (
      window: MessageWindow(start: nextStart, end: nextEnd),
      anchorIndex: anchor,
    );
  }

  /// Shifts down toward newer messages by [step], capped to [maxCount] visible.
  ///
  /// Returns the new window and [anchorIndex] (the prior bottom message, kept
  /// inside the new window via overlap). Returns null when already at [total].
  ({MessageWindow window, int anchorIndex})? loadNewer(
    int total, {
    int step = pageStep,
    int maxCount = maxVisible,
  }) {
    if (end >= total || total <= 0) return null;
    final anchor = (end - 1).clamp(0, total - 1);
    final nextEnd = (end + step).clamp(0, total);
    final nextStart = (nextEnd - maxCount).clamp(0, nextEnd);
    return (
      window: MessageWindow(start: nextStart, end: nextEnd),
      anchorIndex: anchor,
    );
  }

  /// Reconciles the window when [nextTotal] changes (new message sent, reply
  /// added, or message deleted).
  MessageWindow syncForTotal(
    int nextTotal, {
    required bool wasAtTail,
    int maxCount = maxVisible,
  }) {
    if (nextTotal <= 0) return const MessageWindow(start: 0, end: 0);
    if (isEmpty) return MessageWindow.tail(nextTotal);
    if (wasAtTail) {
      final nextEnd = nextTotal;
      var nextStart = start.clamp(0, nextEnd);
      if (nextEnd - nextStart > maxCount) {
        nextStart = nextEnd - maxCount;
      }
      if (nextStart == nextEnd) {
        return MessageWindow.tail(nextTotal);
      }
      return MessageWindow(start: nextStart, end: nextEnd);
    }
    final nextStart = start.clamp(0, nextTotal - 1);
    final nextEnd = end.clamp(nextStart + 1, nextTotal);
    final cappedStart = (nextEnd - nextStart > maxCount)
        ? nextEnd - maxCount
        : nextStart;
    return MessageWindow(start: cappedStart, end: nextEnd);
  }

  @override
  bool operator ==(Object other) =>
      other is MessageWindow && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);
}
