class ApiPage<T> {
  final List<T> items;
  final int? nextOffset;
  const ApiPage({required this.items, this.nextOffset});
  bool get hasMore => nextOffset != null;
}
