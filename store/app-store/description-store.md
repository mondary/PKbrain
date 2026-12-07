# PKbrain — Dossier du store

Matériel de présentation de l'application.
Le bandeau du drawer se règle en trois choix (Masqué qui libère la hauteur,
Original discret, Vague animée), inclus dans la build Stable actuelle.
L’extension widget nécessite une build signée avec App Group ; voir
`../../docs/WIDGETS.md`.

The drawer strip offers three choices (Hidden, which frees up the height;
discreet Original; animated Wave), included in the current Stable build.
Widgets require a signed App Group build; see `../../docs/WIDGETS.md`.
Site/landing interactive : `../website/` — dossier 100 % autonome, c'est tout son contenu que l'on héberge (aperçu : `python3 -m http.server 8000 --directory store/website`).
Captures : `screenshots/` (dérivées des captures natives, régénérables — voir `../README.md`).

---

## Nom

**PKbrain**

## Tagline

**Des notes natives macOS avec calcul inline, palette de commandes et presse-papiers global.**
*Native macOS notes with inline math, a command palette, and a global clipboard.*

## Description courte

FR :
> Notes natives macOS : calcul inline, palette de commandes, tiroir presse-papiers global et raccourcis configurables.

EN :
> Native macOS notes: inline math, command palette, global clipboard drawer, and configurable shortcuts.

## Description longue

### FR

**PKbrain** est une application de notes native macOS (SwiftUI/AppKit). Prenez des notes avec un calcul inline évalué en direct, une palette de commandes accessible au clavier et un presse-papiers global qui capture tout ce que vous copiez.

#### ✨ Fonctionnalités clés
- **Palette de commandes (Cmd+K)** — recherche titre/contenu, navigation clavier, création et ouverture de notes en un instant
- **Calcul inline dans les notes** — évaluation en direct, variables par lignes, conversions d'unités
- **Icônes inline automatiques** — plus de 300 icônes techniques insérées après les mots reconnus
- **Raccourcis globaux configurables** — focus sur la dernière note, création de note, raccourcis éditables dans les préférences
- **Tiroir presse-papiers global** — capture texte, URL, images, fichiers et couleurs hex, avec recherche instantanée, filtres, favoris, épingles en tête, tags et collage direct dans la dernière app active
- **Fenêtre PKClipboard** — grille paginée, raccourcis ⌘1–⌘9, aperçus agrandis, mode paramètres intégré
- **Archivage des notes** — une note archivée quitte le bureau sans être supprimée : elle ne se rouvre ni au lancement ni avec « Afficher toutes les notes », et reste consultable/restaurable dans la vue Archives
- **Notes sur tous les bords** — collez une note à gauche, à droite, en bas ou en haut ; double-clic pour choisir le côté, menu « Sticker toutes les notes » pour tout ranger d’un coup
- **Stockage Markdown par note** — historique de versions, migration JSON, import/export, backups automatiques horodatés
- **Internationalisation** — 5 langues : anglais, français, espagnol, allemand, italien
- **Intégration Spotlight / Raycast / Alfred** — URLs `pkbrain://` (nouvelle note, dernière note, liste, clipboard)
- **Menubar native** — actions rapides, tiroir presse-papiers, accès aux réglages

### EN

**PKbrain** is a native macOS notes app (SwiftUI/AppKit). Take notes with live inline calculation, a keyboard-driven command palette, and a global clipboard that captures everything you copy.

#### ✨ Key features
- **Command palette (Cmd+K)** — title/content search, keyboard navigation, instant note creation and opening
- **Inline calculator in notes** — real-time evaluation, per-line variables, unit conversions
- **Automatic inline icons** — 300+ technical icons inserted after recognized words
- **Configurable global shortcuts** — focus last note, create note, editable shortcuts in preferences
- **Global clipboard drawer** — captures text, URLs, images, files, and hex colors, with instant search, filters, favorites, pinned block, tags, and direct paste into the last active app
- **PKClipboard window** — paginated grid, ⌘1–⌘9 shortcuts, enlarged previews, built-in settings mode
- **Note archiving** — an archived note leaves the desktop without being deleted: it no longer reopens at launch or with “Show all notes”, and stays viewable/restorable in the Archives view
- **Notes on every edge** — stick a note left, right, bottom or top; double-click to pick a side, and “Stick all notes” arranges everything at once
- **Markdown-first per-note storage** — version history, JSON migration, import/export, timestamped automatic backups
- **Internationalization** — 5 languages: English, French, Spanish, German, Italian
- **Spotlight / Raycast / Alfred integration** — `pkbrain://` URLs (new note, last note, list, clipboard)
- **Native menu bar** — quick actions, clipboard drawer, settings access

## Captures

| Fichier | Sujet |
|---|---|
| `01-presse-papiers-tiroir.png` | Le tiroir presse-papiers natif : cartes par application, filtres, recherche |
| `02-pkclipboard-par-application.png` | La fenêtre PKClipboard : collection classée par application, notes incluses |
| `03-notes-autocollantes.png` | Les sticky notes natives (calcul inline, listes, couleurs) |
| `04-notes-archivees.png` | La vue Notes archivées : consultation, restauration et mise à la corbeille |

## Offre

- **Modèle** : Open Source
- **Prix** : Gratuit

## Plateformes

- GitHub Releases : https://github.com/mondary/PKbrain/releases

## Liens

- **Repo** : https://github.com/mondary/PKbrain
