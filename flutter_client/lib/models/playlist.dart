class Playlist {
  final String id;     //GUID
  final String name;
  final String? description;
  final bool isPublic;
  final int userId;
  final String? ownerName;
  final DateTime? updatedAt;

  Playlist({
    required this.id,
    required this.name,
    this.description,
    required this.isPublic,
    required this.userId,
    this.ownerName,
    this.updatedAt,
  });

  factory Playlist.fromJson(Map<String, dynamic> json) {
    final rawUpdatedAt = json['updated_at'];
    return Playlist(
      id: json['id'].toString(),
      name: json['name'],
      description: json['description'],
      isPublic: json['is_public'],
      userId: json['user_id'] ?? 0,
      ownerName: json['owner_name'],
      updatedAt: rawUpdatedAt is String && rawUpdatedAt.isNotEmpty
          ? DateTime.tryParse(rawUpdatedAt)
          : null,
    );
  }
}