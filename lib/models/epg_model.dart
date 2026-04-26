class EpgProgramme {
  final String channelId;
  final String title;
  final String description;
  final DateTime startTime;
  final DateTime endTime;

  EpgProgramme({
    required this.channelId,
    required this.title,
    required this.description,
    required this.startTime,
    required this.endTime,
  });

  // How far through this programme we are (0.0 to 1.0)
  double get progress {
    final now = DateTime.now();
    if (now.isBefore(startTime)) return 0.0;
    if (now.isAfter(endTime)) return 1.0;
    final total = endTime.difference(startTime).inSeconds;
    final elapsed = now.difference(startTime).inSeconds;
    return elapsed / total;
  }

  // Is this programme currently airing?
  bool get isLive {
    final now = DateTime.now();
    return now.isAfter(startTime) && now.isBefore(endTime);
  }

  // Duration in minutes
  int get durationMinutes {
    return endTime.difference(startTime).inMinutes;
  }
}