<img src="docs/icon.png" width="96" alt="">

# Drawer

Un petit historique du presse-papiers, natif, pour macOS. Appuie sur **⌥V** : un panneau s'ouvre à côté du curseur de texte avec tout ce que tu as copié (textes, liens, images, fichiers).

Sans compte. Tout ce que tu copies reste sur ton Mac. La seule requête réseau de Drawer est une vérification quotidienne de nouvelle version sur GitHub, que tu peux couper dans les Réglages.

[**Télécharger pour Mac**](https://github.com/Drayk0/drawer/releases/latest/download/Drawer.zip) · [English](README.md)

![Le panneau de Drawer : l'historique à gauche, l'aperçu à droite](docs/screenshot.png)

## Installer

macOS 14 ou plus récent, Apple Silicon ou Intel.

1. [Télécharge Drawer.zip](https://github.com/Drayk0/drawer/releases/latest/download/Drawer.zip), décompresse-le et glisse **Drawer** dans ton dossier Applications.
2. Ouvre-le. macOS le bloque la première fois, car l'appli n'est pas notariée par Apple. Clique sur **Terminé**.
3. Va dans **Réglages Système › Confidentialité et sécurité**, descends et clique sur **Ouvrir quand même**.

Ou fais tout avec une seule commande dans le Terminal, sans cet avertissement :

```sh
curl -fsSL https://raw.githubusercontent.com/Drayk0/drawer/main/install.sh | bash
```

Autorise ensuite Drawer dans **Réglages Système › Confidentialité et sécurité › Accessibilité** pour qu'il puisse coller à ta place. Sans ça, il copie l'élément et tu le colles toi-même. Après une mise à jour, macOS redemande cette autorisation (retire Drawer de la liste puis ajoute-le de nouveau), car l'appli n'est pas signée avec un certificat Apple.

Drawer s'ajoute à l'ouverture de session au premier lancement. Décoche **Ouvrir au démarrage** dans son menu si tu n'en veux pas.

## Ce que ça fait

- S'ouvre à côté du curseur de texte (ou de la souris) et se déplace à la main
- La recherche ignore les accents et trouve aussi le texte dans les captures d'écran, sans rien envoyer
- Filtres : tout, texte, liens, images, fichiers
- Sélectionne plusieurs éléments (⌘-clic, ⇧-clic, ⇧↑↓, ⌘A) et colle-les d'un coup
- Épingle ce que tu réutilises : un élément épinglé n'est jamais effacé tout seul
- Supprime avec ⌘⌫, annule avec ⌘Z
- Ignore les gestionnaires de mots de passe, les contenus masqués et les applis de ton choix
- Garde 100, 500 ou 1000 éléments, et peut les oublier après un jour, une semaine ou un mois
- En français et en anglais, selon la langue du Mac
- Prévient quand une nouvelle version sort, sans rien télécharger ni installer

## Touches

| Touche | Action |
|---|---|
| ⌥V | Ouvrir ou fermer le panneau (se change dans les Réglages) |
| ↑ ↓ / souris | Sélectionner (l'élément sous le pointeur est sélectionné au passage) |
| Entrée, ⌘V ou double-clic | Coller |
| ⇧⌘V ou ⇧Entrée | Coller sans mise en forme |
| ⌘C | Copier, pour coller où tu veux |
| ⌘1 … ⌘9 | Coller le n-ième élément |
| ⌘P | Épingler |
| ⌘⌫ / ⌘Z | Supprimer / annuler |
| Tab / ⇧Tab | Filtre suivant / précédent |
| Échap | Vider la recherche, puis fermer |

## Le compiler soi-même

Demande macOS 14 et Xcode 15.3 ou plus récent (ou ses outils en ligne de commande, Swift 5.10).

```sh
./build.sh            # crée build/Drawer.app
./build.sh --install  # le copie dans /Applications et le lance
./build.sh --release  # appli universelle, signée ad hoc, dans build/Drawer.zip
```

L'appli est signée avec ton certificat Apple Development si tu en as un, sinon ad hoc. Avec une signature ad hoc, macOS voit chaque compilation comme une nouvelle appli : retire Drawer de la liste Accessibilité puis ajoute-le de nouveau.

Auto-test : `swift build && .build/debug/Drawer --selftest`

## Données

L'historique est dans `~/Library/Application Support/Drawer/` (`items.json` et un dossier `images/`), non chiffré. Il est protégé par FileVault si tu l'utilises, et inclus dans les sauvegardes Time Machine.

## Désinstaller

Quitte Drawer, puis supprime `/Applications/Drawer.app` et `~/Library/Application Support/Drawer/`. Pour oublier aussi ses réglages : `defaults delete io.github.drayk0.drawer`. Retire-le de **Réglages Système › Général › Ouverture** s'il y est encore.

## Licence

[MIT](LICENSE)
