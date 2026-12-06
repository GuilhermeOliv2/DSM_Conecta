class Destaque {
  const Destaque({
    required this.id,
    required this.titulo,
    required this.descricao,
    required this.categoria,
    this.imagemUrl,
  });

  factory Destaque.fromJson(Map<String, dynamic> json) => Destaque(
    id: json['id'] as String,
    titulo: json['title'] as String,
    descricao: json['description'] as String,
    categoria: json['category'] as String,
    imagemUrl: json['image_url'] as String?,
  );

  final String id;
  final String titulo;
  final String descricao;
  final String categoria;
  final String? imagemUrl;
}
