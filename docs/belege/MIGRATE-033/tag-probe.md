# Tag-Ruleset opus-tests: Probe mit dem HQ-Token (MIGRATE-033, #49 K4)

- 17.12.2026 ~23:55Z: Tag-Ruleset `opus-tests` (ID 29860920) angelegt mit Justins Admin-Login (auf sein Ja): Ziel `refs/tags/opus-tests/*`, Regeln creation, update, deletion; Bypass nur Rolle „Repository admin“. Branch-Ruleset `sammel` (ID 29860922): `refs/heads/sammel/*`, kein Löschen, kein Force-Push, Bypass leer; Pflicht-Check `hook-tests` folgt nach Teil B.
- 23:55:56Z, fein granulares Session-Token der HQ (Konto JustinGoermez, kein Administration-Recht): `git push origin 01c0289:refs/tags/opus-tests/PROBE-000` → angenommen mit „Bypassed rule violations … Cannot create ref due to creations being restricted“. Probe-Tag danach gelöscht, ebenfalls per Bypass.
- Ergebnis: Die HQ setzt die Tags `opus-tests/<ticket>` selbst, kein Rückfall-Klick nötig. Konten mit Rolle `write` (z. B. saskiakc) haben keinen Bypass.
- Grenze (Security gelb, Folgeticket #57): Jede Session mit einem Token des Admin-Kontos hat denselben Bypass; gegen solche Sessions beweist der Tag-Vergleich nichts.
