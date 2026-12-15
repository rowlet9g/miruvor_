/// Global positions are the upper cells of 1×2 bottles, in row-major order.
class CellarGrid {
  static const side = 6;
  static const cells = side * side;
  static int page(int slot) => slot ~/ cells;
  static bool fits(int slot) => slot >= 0 && slot % cells < cells - side;

  final _occupied = <int>{};
  CellarGrid([Iterable<int> slots = const []]) {
    slots.forEach(occupy);
  }

  bool free(int slot) =>
      fits(slot) &&
      !_occupied.contains(slot) &&
      !_occupied.contains(slot + side);

  int? at(int cell) {
    if (free(cell)) return cell;
    if (cell % cells >= side && free(cell - side)) return cell - side;
    return null;
  }

  int _cursor = 0;
  int take([int? preferred]) {
    if (preferred != null && free(preferred)) {
      occupy(preferred);
      return preferred;
    }
    while (!free(_cursor)) {
      _cursor++;
    }
    occupy(_cursor);
    return _cursor;
  }

  void occupy(int slot) {
    _occupied.add(slot);
    _occupied.add(slot + side);
  }
}
