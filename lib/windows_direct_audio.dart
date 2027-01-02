/// One automatic device-audio attempt per authorized Windows mic turn.
class WindowsDirectAudioTurn {
  bool authorized = false;
  int _generation = 0;
  int? _attempted;

  int? update({
    required bool allowed,
    required bool ready,
    required bool busy,
  }) {
    if (!allowed) {
      if (authorized) _generation++;
      authorized = false;
      return null;
    }
    if (!authorized) {
      authorized = true;
      _generation++;
    }
    if (!ready || busy || _attempted == _generation) return null;
    _attempted = _generation;
    return _generation;
  }

  bool isCurrent(int generation) => authorized && _generation == generation;
}
