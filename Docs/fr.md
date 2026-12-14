# NTFS Writer pour Mac

[Télécharger la bêta pour Mac](https://github.com/BackPackerDz/ntfs-writer/releases/download/v0.2.0-beta.1/NTFS-Writer.dmg) · [English](../README.md)

Tu peux lire un disque NTFS dans le Finder, mais tu n’arrives pas à y coller des fichiers ? Glisse-les dans NTFS Writer. L’app crée un nouveau dossier sur le disque et relit chaque fichier pour vérifier la copie. Le Finder reste en lecture seule.

<img src="app-fr.png" width="620" alt="NTFS Writer en français avec le bouton Tester sans disque">

**Bêta pour Mac Apple Silicon sous macOS 26.** Les tests ont été réalisés sur des disques virtuels. Les essais sur disque USB physique et la relecture sous Windows restent à faire. Utilise un disque de test ou un disque dont tu as une sauvegarde.

## Installer l’app

1. Ouvre le fichier **NTFS-Writer.dmg**, puis glisse **NTFS Writer** dans **Applications**.
2. Éjecte l’image d’installation et ouvre l’app depuis Applications.
3. Sans disque externe branché, clique sur **Tester sans disque**. L’app écrit un fichier d’essai sur un disque virtuel temporaire de 64 Mio, le relit et supprime l’image. Attends le message **Test NTFS réussi**.

L’app fonctionne sans Terminal, Homebrew, macFUSE ni redémarrage. Les fichiers restent sur ton Mac et ton disque. Aucun compte à créer.

**Si macOS bloque l’ouverture**, cette bêta n’a pas de signature Developer ID et Apple ne l’a pas notariée. Si tu fais confiance au projet et que tu as vérifié le téléchargement, essaie d’ouvrir l’app une fois. Va ensuite dans **Réglages Système → Confidentialité et sécurité** et cherche **Ouvrir quand même** pour NTFS Writer. [Lis les explications d’Apple](https://support.apple.com/fr-fr/102445). Si macOS signale un fichier endommagé ou malveillant, arrête-toi. Garde les protections du Mac activées.

## Copier des fichiers

1. Branche ton disque NTFS. Ferme les fichiers ouverts sur ce disque.
2. Dépose tes fichiers ou dossiers dans la fenêtre. Vérifie la destination et le nom du nouveau dossier.
3. Clique sur **Copier sur le disque** et confirme. Le disque disparaît temporairement du Finder. macOS peut demander une autorisation.
4. Laisse le disque branché jusqu’à **Copie vérifiée**. Clique sur **Afficher dans le Finder** pour revoir les fichiers, puis éjecte le disque dans le Finder.

Chaque transfert crée un dossier à la racine du disque. L’app refuse les doublons et compare les empreintes SHA‑256 après la copie. Une interruption peut laisser un dossier incomplet. Une déconnexion pendant l’écriture peut endommager le disque. Conserve tes originaux.

## Langue et dépannage

- **Langue** — Clique sur le globe en haut à droite pour choisir **Suivre macOS**, **English** ou **Français**. Le choix est mémorisé. Les fenêtres système suivent la langue choisie dans macOS.
- **Disque absent** — Sélectionne-le dans le Finder et presse ⌘I pour vérifier son format. Seuls les volumes NTFS externes montés en lecture seule sur un support inscriptible sont proposés.
- **Écriture refusée** — Si le disque est occupé, ferme les documents ouverts et réessaie. Si Windows a laissé le volume en veille prolongée ou à vérifier, contrôle le disque sous Windows puis arrête complètement Windows.
- **Limites** — L’app copie les données et les dossiers. Elle refuse les liens symboliques et fichiers spéciaux. Les permissions, dates d’origine, attributs étendus et fourches de ressources du Mac ne sont pas conservés. Évite les applications et les bibliothèques Photos.
- **Désinstallation** — Quitte l’app après le transfert et mets-la à la corbeille. Aucun pilote à désinstaller.
