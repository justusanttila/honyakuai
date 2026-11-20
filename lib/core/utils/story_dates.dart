/// When a story started and when its latest chapter came out, such as
/// "Started Mar 2019 · Latest chapter 17 May 2024"; null when neither date
/// is known. A finished story's newest chapter is its "Last chapter", and
/// a short story was just "Posted".
String? storyDatesLabel({
  DateTime? started,
  DateTime? latest,
  bool finished = false,
  bool shortStory = false,
}) {
  final parts = [
    if (started != null)
      '${shortStory ? 'Posted' : 'Started'} ${_month(started)} ${started.year}',
    if (latest != null && !shortStory)
      '${finished ? 'Last' : 'Latest'} chapter '
          '${latest.day} ${_month(latest)} ${latest.year}',
  ];
  return parts.isEmpty ? null : parts.join(' · ');
}

String _month(DateTime d) => const [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
][d.month - 1];
