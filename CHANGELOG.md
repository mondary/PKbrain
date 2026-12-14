# Changelog

Format Keep a Changelog — les versions suivent le CalVer `YYYY.MM.PATCH`.
`CHANGELOG.md` est la source de vérité de la version (les scripts de build la
lisent en tête de fichier ; `src/macos/PKbrain/Resources/VERSION` n'est qu'un
repli embarqué, régénéré à chaque version).

## [2026.12.35] - 2026-12-14

### Fixed
- Signature stable : les builds locaux réutilisent l’identité Apple Development (ou Developer ID) au lieu d’une signature ad-hoc. macOS TCC identifie désormais PKbrain de façon stable, donc les autorisations « Enregistrement de l’écran » et « Accessibilité » ne sont plus perdues à chaque mise à jour. Repli ad-hoc sur les runners CI sans certificat.

## [2026.12.34] - 2026-12-14

### Fixed
- Fenêtre PKClipboard : `Cmd+Option+V` la ramène réellement au premier plan (activation de l’app, déminiaturisation, tous les Spaces) et le bouton du tiroir l’ouvre au lieu de la basculer.
- Tiroir presse-papiers : `Entrée` sur une note colle son contenu au lieu d’ouvrir la note ; `Cmd+Entrée` ouvre la note. `Cmd+Option+V` n’est plus avalé par le tiroir comme un `Cmd+V`.
- OCR : alerte de permission « Enregistrement de l’écran » affichée au premier plan, capture asynchrone (l’app ne bloque plus), format PNG explicite et panneau « Aucun texte détecté » même en mode presse-papiers.

## [2026.12.33] - 2026-12-14

### Changed
- Le raccourci par défaut du tiroir presse-papiers revient à `Cmd+Shift+V`, comme avant la 2026.12.32. Il reste configurable dans Réglages → Raccourcis pour les utilisateurs qui préfèrent une autre combinaison.

## [2026.12.32] - 2026-12-10

### Fixed
- Le raccourci global du tiroir presse-papiers n’est plus `Cmd+Shift+V` (raccourci standard des gestionnaires d’historique Paste, PastePal, Maccy, qu’il volait à l’app active) : il passe à `Ctrl+Option+V` et devient configurable dans Réglages → Raccourcis. L’entrée de menu reflète le raccourci choisi.

## [2026.12.31] - 2026-12-08

### Fixed
- « Redémarrer PKbrain » relance réellement l’app : le helper détaché attend la fermeture du processus avant de relancer, au lieu de quitter sans rien faire. Utilisé aussi par le changement de langue.

## [2026.12.30] - 2026-12-07

### Fixed
- Les languettes de notes ne s’affichent plus par-dessus les vidéos et applications en plein écran ; elles restent sur le bureau et reviennent à la sortie du plein écran.

## [2026.12.29] - 2026-12-07

### Changed
- Page du store : galerie repensée en deux colonnes lisibles, titre « Tout ce que PKbrain sait faire », 31 cartes visuelles couvrant toutes les fonctionnalités (recherche, favoris, versions, corbeille, liste, import/export, sauvegardes, pkbrain://, menu bar, Sparkle, natif, etc.).

## [2026.12.28] - 2026-12-07

### Changed
- Page du store : galerie visuelle de 18 cartes (tiroir, PKClipboard, notes, archives, V4, URL, couleurs, fichiers, calcul, icônes, OCR, palette, raccourcis, apparence, Sticker toutes les notes, widgets, Markdown, réglages) ; la liste exhaustive reste disponible en dessous.

## [2026.12.27] - 2026-12-07

### Changed
- Page du store : ajout de la section « Toutes les fonctionnalités, une par une » (presse-papiers, notes et bords V4, calculs, OCR, productivité, données, réglages et plateforme) en plus du bureau Mac et de la section V4.

## [2026.12.26] - 2026-12-07

### Changed
- Page du store reconstruite sur le bureau Mac avec fond d’écran, section V4 (notes sur les quatre bords) et liste complète des fonctionnalités : presse-papiers, aperçus URL/couleurs, OCR, calculs, icônes, archives, réglages et plateforme.

## [2026.12.25] - 2026-12-07

### Changed
- Page du store mise à jour : notes sur les quatre bords, double-clic, « Sticker toutes les notes », V4 et apparence du drawer en Stable.
- Lien de téléchargement direct `PKbrain.dmg` ajouté à la release 2026.12.24.

## [2026.12.24] - 2026-12-07

### Added
- Menu « Sticker toutes les notes » avec sous-menu haut, bas, gauche, droite, dans le menu de la barre des menus, le menu Fenêtre et le menu du Dock.

### Fixed
- Les languettes restent à leur bord quand PKwindowsManagement recentre toutes les fenêtres : leur position est verrouillée après un déplacement externe.

## [2026.12.23] - 2026-12-07

### Added
- Collage des notes en bas (et en haut) de l’écran, avec languette horizontale, boutons et menu dédiés.
- Double-clic au centre de la barre d’actions pour coller la note en bas.
- Indicateur ▼/▲ dans le menu de la barre des menus pour les notes collées en bas ou en haut.

### Fixed
- Les languettes ne sont plus considérées comme des fenêtres par le gestionnaire de fenêtres (sous-rôle Accessibility flottant) : « centrer toutes les fenêtres » ne les déplace plus.

## [2026.12.22] - 2026-12-07

### Fixed
- « Masquer toutes les notes » masque les notes libres mais conserve les languettes déjà collées aux bords de l’écran.

## [2026.12.21] - 2026-12-07

### Fixed
- Les languettes d’un même bord se chevauchent réellement de 5 % (marge du panneau comprise), au lieu de laisser un espace entre elles.
- Une note ouverte depuis le menu ou détachée passe au-dessus de la fenêtre principale et du tiroir presse-papiers.

## [2026.12.20] - 2026-12-07

### Changed
- Les languettes d’un même bord se chevauchent légèrement (environ 5 %) au lieu de se recouvrir complètement.
- Inclinaison inversée : la partie basse est plus large, pour une lecture horizontale plus naturelle.
- Le menu de la barre des menus indique le bord des notes épinglées (◀ gauche, ▶ droite).

### Fixed
- Une note collée ne recouvre plus entièrement une autre note déjà présente sur le même bord.

## [2026.12.19] - 2026-12-07

### Note pour MIKA
La V4 est la première version officielle Stable des notes latérales : collez chaque note au bord gauche ou droit, à la hauteur voulue, et ramenez-la au centre d’un clic.

### Added
- V4 majeure : notes latérales individuelles, languettes colorées, hauteur libre et retour au centre.
- Double-clic sur la moitié gauche ou droite de la barre de titre pour coller la note du côté correspondant.
- Boutons toujours visibles pour coller à gauche et à droite, menu contextuel de la note et de la languette.

### Changed
- Le bouton de mise à jour affiche « Mettre à jour vers … » et la page À propos affiche la version réellement installée.

### Fixed
- Les builds locales utilisent la configuration release : Sparkle et « Rechercher les mises à jour » fonctionnent comme dans la build publiée.
- Clic droit sur l’icône du Dock : « Rechercher les mises à jour… » est actif.

## [2026.12.18] - 2026-12-07

### Changed
- Double-clic sur la barre de titre : la moitié gauche colle la note au bord gauche, la moitié droite au bord droit. Le côté n’est plus aléatoire, et l’infobulle de la barre explique le geste.

## [2026.12.17] - 2026-12-07

### Added
- Publication officielle Stable de la refonte des notes latérales : languettes individuelles à gauche ou à droite, hauteur libre, clic pour ramener la note au centre.
- Double-clic sur la barre de titre pour coller la note aléatoirement à gauche ou à droite ; deux boutons toujours visibles dans la barre de titre.
- Menu contextuel de la languette et de la note : coller à gauche, coller à droite, détacher.

### Changed
- Les languettes ont désormais un fond transparent, des coins arrondis côté écran et un bord qui passe franchement sous l’écran.
- Le bouton de mise à jour affiche « Mettre à jour vers … » et la page À propos affiche la version réellement installée.

### Fixed
- Les builds locales utilisent la configuration release : Sparkle et « Rechercher les mises à jour » fonctionnent comme dans la build publiée.
- Clic droit sur l’icône du Dock : « Rechercher les mises à jour… » est actif.

## [2026.12.16] - 2026-12-07

### Fixed
- Languette collée : plus de fond ni de coin carré visible ; le bord passe franchement sous l’écran et seuls les deux coins arrondis côté écran restent visibles.
- Double-clic sur la barre de titre : il colle bien la note à gauche ou à droite, y compris sur le champ du titre.
- Clic droit sur l’icône du Dock : « Rechercher les mises à jour… » est maintenant actif et affiche l’état de mise à jour.

## [2026.12.15] - 2026-12-07

### Changed
- Languettes latérales : tous les coins restent arrondis et le bord incliné est davantage masqué par l’écran, sans coin carré visible.
- Deux boutons toujours visibles dans la barre de titre collent la note au bord gauche ou droit.
- Double-clic sur la barre de titre : la note se colle aléatoirement à gauche ou à droite ; un clic sur sa languette la ramène au centre.

### Fixed
- La version réellement installée est affichée à côté du bouton de mise à jour, pour la distinguer de la dernière version publiée.

## [2026.12.14] - 2026-12-07

### Changed
- Le bouton de mise à jour s’intitule désormais « Mettre à jour vers … » et installe la version directement via Sparkle, sans passer par GitHub.

## [2026.12.13] - 2026-12-07

### Changed
- Languettes latérales : papier légèrement incliné à 10°, coins arrondis uniquement côté écran, bord collé partiellement masqué par le bord de l’écran — l’effet « post-it glissé sous le bord » remplace le rectangle flottant.
- Clic droit sur une note ou sur sa languette : coller au bord gauche ou droit, ou détacher la note. Ce menu évite le conflit avec le snap de fenêtres du gestionnaire de fenêtres.

## [2026.12.12] - 2026-12-07

### Fixed
- La publication du feed Dev force la sortie de la branche de travail avant de committer sur `main`, sans conflit avec l’appcast généré.

## [2026.12.11] - 2026-12-07

### Fixed
- Le feed Dev est publié directement sur `main` sans rejouer la branche de travail, ce qui évite un conflit d’appcast et permet à Sparkle de voir la nouvelle build.

## [2026.12.10] - 2026-12-07

### Changed
- L’alerte « Aucune mise à jour disponible » ne propose plus d’ouvrir GitHub : la mise à jour reste entièrement gérée par Sparkle dans l’application.

## [2026.12.9] - 2026-12-07

### Fixed
- « Rechercher les mises à jour » explique désormais clairement quand la build installée est en avance sur le canal.
- Les builds Dev locales portent un numéro technique immédiatement inférieur au prochain build publié, pour qu’une mise à jour publiée soit réellement proposée.
- Le déploiement Dev se déclenche aussi depuis une branche `release/**`, plus seulement `dev`.

## [2026.12.8] - 2026-12-07

### Fixed
- Dans les Nouveautés d’une build Dev, « Voir sur GitHub » ouvre la préversion `dev` au lieu de demander un tag Stable inexistant.

## [2026.12.7] - 2026-12-07

### Added
- Ancrage individuel des notes à gauche ou à droite, depuis leur titre ou par glisser-déposer. Chaque languette garde sa couleur et sa hauteur ; un clic ou un glissement vers l’intérieur ramène la note au centre avec une animation adaptée au réglage « Réduire les animations ».

## [2026.12.6] - 2026-12-03

### Note pour MIKA
La dernière note utilisée ne s’ouvre plus automatiquement au lancement : c’est le nouveau comportement par défaut. Pour retrouver l’ancien comportement, active « Rouvrir les notes au lancement » dans Réglages > Général.

### Added
- Ouverture automatique des Nouveautés au premier lancement après une mise à jour (comparaison de la version de base).
- Le bouton « Nouveautés » reste disponible dans À propos > Mises à jour.

### Changed
- Le texte de la note Mika précise qu’il s’agit de la dernière note utilisée, pas de toutes les notes.

## [2026.12.5] - 2026-12-03

### Note pour MIKA
Les notes ne s’ouvrent plus automatiquement au lancement : c’est le nouveau comportement par défaut. Pour retrouver l’ancien comportement, active « Rouvrir les notes au lancement » dans Réglages > Général.

### Added
- Bouton « Nouveautés » dans À propos > Mises à jour : affiche le journal de la version installée et ouvre la release GitHub.
- Les notes Sparkle Stable et Dev reprennent les messages complets de la version.

### Fixed
- Protection des notes contre la perte lors d’un chargement incomplet (déjà en 2026.12.4).
- Icône du Dock sans voile rosé sur les builds Dev.

### Changed
- Clic sur l’icône du Dock : afficher / masquer toutes les notes.
- Réglage « Rouvrir les notes au lancement », désactivé par défaut.

## [2026.12.4] - 2026-12-03

### Fixed
- Protection des notes : un chargement partiel ou illisible ne peut plus être sauvegardé comme un état vide ; les fichiers remplacés ou orphelins sont déplacés dans `Archive/Pruned/<date>/` au lieu d’être supprimés.
- Icône du Dock : suppression du voile rosé appliqué aux builds Dev.

### Changed
- Clic sur l’icône du Dock : afficher / masquer toutes les notes ; menu contextuel aligné sur « Afficher toutes les notes » / « Masquer toutes les notes ».
- Nouveau réglage « Rouvrir les notes au lancement », désactivé par défaut : PKbrain démarre avec les notes masquées.
- Page de promotion mise à jour avec le nouveau comportement de lancement.

### Note pour Mika
Les notes ne s’ouvrent plus automatiquement au lancement : c’est le nouveau comportement par défaut. Pour retrouver l’ancien comportement, active « Rouvrir les notes au lancement » dans Réglages > Général.

## [2026.12.3] - 2026-12-03

### Fixed
- Perte de notes : un chargement partiel ou illisible ne peut plus être sauvegardé comme un état vide. Si des fichiers Markdown existent mais n'ont pas pu être lus, l'app refuse de créer une note de remplacement et bloque toute sauvegarde vide.
- Les fichiers de notes remplacés, renommés ou orphelins ne sont plus supprimés : ils sont déplacés dans `Archive/Pruned/<date>/` et restent récupérables.
- Les nouvelles notes sont écrites avant le retrait des anciens fichiers de slug, et un fichier appartenant à une autre note n'est jamais écrasé.

## [2026.12.2] - 2026-12-03

### Fixed
- Icône du Dock : suppression du voile rouge rosé appliqué aux builds Dev. L’icône normale reste affichée ; la version Dev demeure identifiable par son suffixe dans le menu et les Réglages.

## [2026.12.1] - 2026-12-03

### Changed
- Clic sur l’icône du Dock : bascule unique afficher / masquer toutes les notes (notes visibles → masquer, sinon afficher).
- Menu contextuel de l’icône du Dock et clic droit de la barre des menus : entrée « Afficher toutes les notes » / « Masquer toutes les notes » alignée sur le menu Fenêtre.
- Nouveau réglage « Rouvrir les notes au lancement » dans Général, désactivé par défaut : PKbrain démarre avec les notes masquées, sauf si l’option est activée.

## [2026.11.13] - 2026-11-17

### Changed
- README anglais : alignement du bandeau V3 avec la version française ; versions affichées synchronisées.

## [2026.11.12] - 2026-11-17

### Added
- Le menu de l’icône de barre des menus affiche désormais la version installée en pied de menu. La build Dev conserve son suffixe pour être distinguée d’une version Stable.

## [2026.11.11] - 2026-11-17

### Fixed
- Drawer en haut : le fond remplit désormais toute la fenêtre et le contenu reste aligné en haut, y compris avec le bandeau masqué. Suppression de la marge transparente qui laissait apparaître les fenêtres derrière, sans rétablir la hauteur du bandeau.
- Vérification de régression du layout SwiftUI sur les trois modes de bandeau, à deux hauteurs, sans ouvrir de fenêtre.

## [2026.11.10] - 2026-11-16

### Fixed
- ⌘⌥A (« Afficher toutes les notes ») ne masquait pas à la deuxième pression : le raccourci du menu Fenêtre ré-affichait les notes juste après que le hotkey global les avait masquées. Tous les chemins basculent désormais via le même basculement dédoublonné, et « Afficher » inclut les fenêtres réduites. Le libellé du menu Fenêtre reflète l’état (Afficher / Masquer).

## [2026.11.9] - 2026-11-16

### Changed
- Bandeau du drawer simplifié à trois choix : **Masqué** (libère réellement la hauteur du drawer), **Original** (le discret caractères) et **Vague** (vraie onde sinusoïdale animée, lisible, à la place des « filtres » défilants). Suppression des surfaces Classique / Verre dépoli / Liquid Glass et du réglage d’opacité, jugés mal réalisés ; retour au fond propre d’origine.

### Fixed
- « Masqué » ne laisse plus d’espace vide : le bandeau passe à 0 pt et la hauteur du drawer diminue d’autant.

## [2026.11.8] - 2026-11-16

### Fixed
- Bandeau du drawer figé et rendu trop discret : le décalage est désormais piloté par l'heure (mouvement garanti, indépendant d'un changement d'état), l'animation démarre et s'arrête correctement. Nouveau ruban animé à l'accent macOS (onde dégradée, onde d'écho en parallaxe, chapelet de points), plus lisible que les caractères Braille ; l'ancien motif reste sélectionnable.

## [2026.11.7] - 2026-11-16

### Fixed
- Animation du drawer hébergé en AppKit : suivi de l’activation via les notifications macOS plutôt que via un `scenePhase` SwiftUI sans scène ; arrêt lorsque l’app est inactive, neuvième vérification locale dédiée.

### Changed
- Extension WidgetKit construite avec succès en CI, métadonnées App Intents incluses ; intégration locale possible sans Xcode via l’artefact CI et la signature d’équipe macOS. L’ajout dans la galerie reste à valider manuellement.
- Diagnostic `--widget-status` : vérifie l’extension embarquée et l’accès à l’App Group sans lancer l’interface ni charger les notes.

## [2026.11.6] - 2026-11-16

### Added
- Drawer : bandeau inférieur masqué, statique ou animé ; onde discrète remplaçant les caractères Braille, arrêt de l’animation lorsque le drawer est masqué, respect de Réduire les animations.
- Apparence du drawer : classique, verre dépoli et Liquid Glass (macOS 26+, repli verre dépoli), opacité du fond réglable sans atténuer les textes ; respect de Réduire la transparence et réglages recherchables FR/EN/DE/ES/IT.
- Extension WidgetKit macOS 14+ : choix d’une note autorisée, tailles petit/moyen/grand et lien `pkbrain://note/<UUID>` ; projection partagée en lecture seule, autorisation explicite par note, retrait des archives/suppressions. L’installation nécessite une extension construite avec Xcode et une signature/App Group communs ; le build ad-hoc sans extension indique cette limite.
- Projet XcodeGen, intégration optionnelle (`scripts/embed_widgets.sh`), CI de compilation WidgetKit et huit vérifications locales sur données fictives (`scripts/check_features.sh`). Aucune migration du stockage Markdown.

### Changed
- `scripts/build_macos.sh --build-only` construit le bundle sans fermer ni lancer l’app.

## [2026.11.5] - 2026-11-11

### Fixed
- Fenêtres de notes vides : le `NSTextView` conservait une largeur de 0 px quand la fenêtre était montée avant le premier layout de son conteneur (notes ouvertes depuis la liste). `EffectHostView` resynchronise désormais la largeur du texte à chaque layout et le contenu s'affiche à nouveau.
- Trace de diagnostic `/tmp/pkbrain-display.log` (longueurs et géométrie réelles à l'ouverture) conservée pour vérifier l'affichage.

## [2026.11.4] - 2026-11-11

### Fixed
- Réouverture des notes au lancement : l'état ouvert/fermé de chaque fenêtre est désormais persisté dans les métadonnées Markdown (`isOpen`) et toutes les notes qui étaient ouvertes se rouvrent, au lieu de la seule dernière éditée.
- Diagnostic d'affichage : trace `NSLog` du contenu réel de la fenêtre à l'ouverture et au focus depuis la liste (longueur du document et du `NSTextView`), pour objectiver le cas des notes qui apparaîtraient vides.

## [2026.11.3] - 2026-11-11

### Added
- Landing bilingue FR/EN dans `store/website/` : détection automatique de la langue (`navigator.languages`, défaut FR), bascule manuelle mémorisée, commandes d'installation copiables (DMG, Homebrew, curl), CTA vers la release réelle et lien Ko-fi visible près du CTA.
- Capture native « Notes archivées » (`store/website/assets/archives.png`, listing `04-notes-archivees.png`) ; harness de capture complété (`store/tools/capture-shims.swift`, scène Archives) et README du dossier `store/` mis à jour.

### Changed
- L'ancienne page « bureau Mac interactif » est archivée dans `store/archive/site/`.
- Laïus store (`description-store.md`) : archivage ajouté aux fonctionnalités clés FR/EN et lien GitHub Releases réel ; READMEs FR/EN : le site est décrit comme la landing bilingue.

## [2026.11.2] - 2026-11-11

### Added
- Initialisation agent-ready du dépôt (skill `-pk-init`) : entrées `.env.*` et `.tmp-*` complétées dans le `.gitignore` (les symlinks `.agent`/`.inspi` étaient déjà en place).

## [2026.11.1] - 2026-11-11

### Added
- Archivage des sticky notes : bouton « Archiver » dans la barre d'action d'une note et clic droit sur une carte de la fenêtre Toutes mes notes. Une note archivée quitte le bureau sans être supprimée : elle ne se rouvre ni au lancement ni via « Afficher toutes les notes », et reste consultable dans la nouvelle vue Archives (lecture seule) avec restauration en un clic ou mise à la corbeille.
- Chaînes d'archivage localisées FR/EN/IT/DE/ES.

### Fixed
- Build local cassé par le SDK par défaut des CommandLineTools (27.x, plugin des macros SwiftUI absent du toolchain) : `scripts/build_macos.sh` et `scripts/restart_pkbrain.sh` retombent automatiquement sur le SDK 26.x présent quand aucun Xcode n'est sélectionné.

## [2026.10.7] - 2026-10-23

### Added
- Favoris : étoile sur les cartes, filtre « Favoris » dans le bandeau et la fenêtre standard, et conservation lors des purges automatiques (âge et nombre).
- Séparateur visuel entre le bloc épinglé et le reste de l'historique.

### Changed
- Les cartes épinglées forment désormais un bloc en tête du bandeau, triées par date d'épinglage (la plus récente en premier) ; désépingler les replace à leur position chronologique.
- L'épingle protège aussi de la purge par âge, en plus du plafond en nombre.
- Le clic sur l'épingle sélectionne la carte et fait défiler jusqu'à elle pour rendre le déplacement visible.

### Fixed
- Dédoublonnage des copies consécutives lorsqu'une carte épinglée occupe la tête de l'historique.
- Le message de mise à jour distingue désormais un build installé plus récent du dernier build publié sur le canal choisi, au lieu d'afficher le nom du build Dev comme s'il était plus récent.

## [2026.10.6] - 2026-10-07

### Changed
- Crédits & inspirations disposent d’une section dédiée, distincte d’À propos, avec séparation des ressources utilisées et des inspirations ; Project Library est localisée en français.
- Les builds du canal Dev sont désormais produits depuis la branche `dev`.

## [2026.10.5] - 2026-10-07

### Changed
- À propos compare les builds publiées et installées à partir de leurs numéros numériques (y compris les versions CalVer à points), affiche le statut Stable/Dev et signale une mise à jour disponible dans la sidebar.
- La vérification manuelle et le changement de canal rafraîchissent les appcasts avec cache-busting.

## [2026.10.4] - 2026-10-07

### Added
- Publication automatique des builds Sparkle Dev et des appcasts Stable/Dev, avec DMG pour la première installation du canal Dev.

### Fixed
- Embarquement de Sparkle.framework dans le bundle pour que l'app packagée démarre ; signature EdDSA dédiée à PKbrain pour les appcasts Dev et Stable.

## [2026.10.2] - 2026-10-07

### Added
- Shell de réglages PKmonitor (skill pk-settings-shell) : sidebar 220 pt sur material, recherche profonde des réglages avec surlignage accent, groupes APP / NOTES / PROJETS PK, drapeaux de langue (FR/EN/IT/DE/ES, bascule immédiate) et version en pied — les réglages remplacent le contenu de la fenêtre PKclipboard avec bouton retour vers le studio.
- Section À propos refondue : texte éditorial, canal de mise à jour Stable/Dev, comparaison des dernières versions publiées des deux appcasts, bouton « Rechercher les mises à jour… », footer GitHub / Issues / Ko-fi.
- Section Crédits dans À propos (pattern Pulse) : Jorts, Numara Calculator, Caligator, developer-icons et PastePal nommés et liés, avec note d'implémentation indépendante.
- Page Soutenir (Ko-fi, carte café + CTA rouge, liens GitHub/Issues/projet original/profil PK) et Project Library partagée (10 projets PK, vedette PKbrain avec capture).
- Sparkle : dépendance + UpdaterManager avec canaux (clé "updateChannel"), clés SUFeedURL/SUPublicEDKey dans les Info.plist générés, appcast.xml/appcast-dev.xml squelettes.
- Clic droit sur l'icône de barre de menus : menu compact Settings / Soutenir sur Ko-fi / Rechercher les mises à jour / À propos / Quitter ; clic gauche réordonné (données d'abord, bloc d'actions compact) — chaque item porte un picto 16×16 inline aligné sur le logo Ko-fi.
- Argument de lancement `--open-settings [section]` pour ouvrir les réglages de façon scriptable.

### Changed
- « À propos » du menu et de la barre de menus ouvre désormais l'onglet À propos des Réglages (plus de panneau système).
- La version est lue dans CHANGELOG.md par les scripts de build (build dev : suffixe `-dev.HHMM` + CFBundleVersion epoch pour ordonner Dev/Stable dans Sparkle) ; package_macos.sh ne dépend plus du fichier VERSION racine supprimé.
- AppVersion lit d'abord CFBundleShortVersionString, avec repli sur la ressource VERSION embarquée.

### Fixed
- Versionnage incohérent : scripts hardcodés en 4.2.x, Resources/VERSION en retard, package_macos.sh cassé par la suppression du VERSION racine — tout converge vers le CalVer du CHANGELOG.
- Localisation : bloc « post-it sur les bords » codé en dur en français et carte OCR codée en dur en anglais désormais localisés dans les 5 langues (~75 nouvelles clés par langue, alignées sur les valeurs partagées PKmonitor/PKwindowsManagement).

### Removed
- Code mort : PreferencesWindowController, PreferencesView (NavigationSplitView), GlobalSettingsInClipboardView, PreferencePageHeader, PreferenceSidebarButton, ancien AboutPreferencesView et panneau About système.

## [2026.09.10] - 2026-10-01

### Added
- Bouton « Soutenir sur Ko-fi » également dans le hero du store (haut de page), en plus de la section téléchargement et du pied de page.

### Changed
- Les actions du hero passent à la ligne proprement sur petit écran (flex-wrap).

## [2026.09.9] - 2026-10-01

### Changed
- README FR/EN : les captures du projet amont Jorts sont remplacées par deux vues natives de PKbrain (tiroir presse-papiers, collection PKClipboard), déjà présentes dans le dépôt.

## [2026.09.8] - 2026-10-01

### Added
- Bouton « Soutenir sur Ko-fi » dédié sur la landing store, en plus du lien du pied de page ; badge et section Ko-fi dans les README FR/EN.
- Commande `curl` de téléchargement direct du DMG à côté du `brew install`, avec bouton copier.
- Asset `PKbrain.dmg` à nom stable publié sur la release GitHub : le lien `releases/latest/download/PKbrain.dmg` reste valable d'une version à l'autre.

### Changed
- Les boutons « Télécharger pour Mac » du store (haut et bas de page) pointent désormais vers le DMG de la dernière release en téléchargement direct, au lieu de la page des releases.

## [Unreleased]

### Added
- Landing page animée et responsive dans `store2/`, avec démonstrations des notes, du presse-papiers et de la palette de commandes.
- Playground de présentation dans `store/` : bureau Mac interactif (tiroir presse-papiers, collection par application, sticky notes converties depuis l'historique) et captures natives régénérables via `store/tools/capture-native.swift`.

### Changed
- Un seul dossier `store/` organisé en deux sous-dossiers : `store/website/` (landing 100 % autonome, contenu à héberger tel quel) et `store/app-store/` (laius, bannières, captures de listing) ; vidéo de démo supprimée, captures régénérées depuis le natif, bannière recomposée.

## [2026.09.7] - 2026-09-17

### Changed
- Refacto racine du dépôt : product.html déplacé dans store/ (+ product2.html avec vraies captures), icônes archivées dans design/icons/, dossier experiments et outillage pnpm supprimés.


## [2026.09.6] - 2026-09-16

### Added
- Choix des bords utilisés par les post-it (gauche, droite, bas) dans les réglages.

## [2026.09.5] - 2026-09-14

### Changed
- Les post-it de bord sont désormais masqués et décollés par défaut ; l’affichage collé aux bords reste une option.

## [2026.09.4] - 2026-09-14

### Added
- Option pour afficher ou masquer les petits post-it collés aux bords de l’écran.

## [2026.09.3] - 2026-09-14

### Added
- Choix de la destination des résultats OCR : presse-papiers, fenêtre, ou les deux.

## [2026.09.2] - 2026-09-14

### Changed
- Ajustement du masquage des stickers inférieurs et incrément de version.

## [2026.09.1] - 2026-09-14

### Changed
- Bump de version : cumule les modifications du jour (decks de bords, OCR, CalVer).

## [2026.09.0] - 2026-09-14

### Added
- OCR de capture d'écran façon TRex : sélection d'écran native (`screencapture -i`), reconnaissance de texte Vision (fr-FR + en-US), texte copié dans le presse-papiers + panneau de résultat flottant éditable près du curseur, gestion de la permission Screen Recording.
- Raccourci global ⌥⌘O pour l'OCR, configurable dans Préférences → Raccourcis, visible dans la dropdown du menu bar.
- Numéro de version affiché en bas de la dropdown du menu bar.

### Changed
- Passage du versioning en CalVer `YYYY.MM.PATCH` (fichier `VERSION`).

### Fixed
- Les decks de bords n'affichent plus les mêmes notes sur les trois bords : chaque bord ne déploie que sa part (round-robin bas → gauche → droite).
- `scripts/restart_pkbrain.sh` pointait sur un ancien chemin de projet.
