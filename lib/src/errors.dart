/// Something to tell the person in one line, without a stack trace.
class PomeloException implements Exception {
  const PomeloException(this.message);

  final String message;

  @override
  String toString() => message;
}
