class ImportJob {
  final String id;
  final String userId;
  final String fileName;
  final int rowCount;
  final DateTime createdAt;

  const ImportJob({
    required this.id,
    required this.userId,
    required this.fileName,
    required this.rowCount,
    required this.createdAt,
  });

  factory ImportJob.fromMap(Map<String, dynamic> map) {
    return ImportJob(
      id: map['id'] as String,
      userId: map['user_id'] as String,
      fileName: map['file_name'] as String,
      rowCount: map['row_count'] as int,
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }

  Map<String, dynamic> toInsertMap() {
    final map = <String, dynamic>{
      'user_id': userId,
      'file_name': fileName,
      'row_count': rowCount,
    };
    if (id.isNotEmpty) {
      map['id'] = id;
    }
    return map;
  }
}
