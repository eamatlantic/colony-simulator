# Testing Checklist

Status: **Planned. Not implemented.**

Every feature lands with: unit tests for pure logic, a manual Studio check, and a note in CHANGELOG.md of exactly what was tested and how.

Phase 0 checks:
- [ ] Rojo syncs src/ into Studio with no errors
- [ ] Server output shows '[ColonySim] Config loaded. 4 studs/m, map 512 cells.'
- [ ] Client output shows '[ColonySim] Client bootstrap loaded.'
- [ ] Studio script analysis shows no errors in src/shared/Config
