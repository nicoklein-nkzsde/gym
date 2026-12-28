# Gym

Minimalistische Trainings-App: drei Trainingstage, Gewicht und Ausführung pro Satz, Pausentimer, Kalender, Fortschritt pro Monat und Profil mit Statistiken und Messungen.

**App öffnen:** https://nicoklein-nkzsde.github.io/gym/

Auf dem iPhone in Safari öffnen, auf Teilen tippen und „Zum Home-Bildschirm“ wählen. Danach läuft sie im Vollbild und auch offline.

Trainingsdaten bleiben auf dem Gerät und landen nicht in diesem Repo. Unter „Profil“ lassen sie sich sichern und wieder laden.

## Aufbau

- `index.html`: komplette App ohne Build-Schritt
- `body.js`: 3D-Körper mit Gelenken, macht die Übungen vor
- `g/`: Bilder der Geräte
- `start/`: Startbilder fürs iPhone
- `sw.js`: Offline-Speicher. Die Versionsnummer darin bei jeder Änderung erhöhen.

## Lizenzen

- 3D-Körper (`body.js`): abgeleitet von [Z-Anatomy](https://www.z-anatomy.com), das auf BodyParts3D (The Database Center for Life Science) basiert, unter [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/deed.de). Bearbeitet: Auswahl der Muskeln, Vereinfachung, Muskelgruppen.
- Schrift: Geist, SIL Open Font License, siehe `fonts/LICENSE-Geist.txt`
- Punktziffern: Doto, SIL Open Font License, siehe `fonts/LICENSE-Doto.txt`

## Duell-Modus

Freunde treten 7 Tage gegeneinander an, es zählt die eigene Steigerung. Die Datenbank steht in `server/duell.sql` (Postgres, z. B. Supabase). Danach Projekt-Adresse und öffentlichen Schlüssel (`sb_publishable_…`) in `index.html` bei `const SRV` eintragen. Niemals den geheimen Schlüssel verwenden. Ohne Eintrag läuft eine Vorschau mit Testgegnern.
