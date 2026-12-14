# NTFS Writer pour Mac

[**Télécharger la bêta pour Mac**](https://github.com/BackPackerDz/ntfs-writer/releases/download/v0.3.0-beta.1/NTFS-Writer.dmg) · [English](../README.md)

Copie directement depuis le Finder vers un disque NTFS. L’application peut reconnaître tes disques quand tu les rebranches.

<img src="app-fr.png" width="620" alt="NTFS Writer en français avec le mode Finder et l’accès automatique">

**Bêta pour Mac Apple Silicon sous macOS 26.** Utilise un disque de test ou sauvegardé. Nous avons vérifié le copier-coller dans le Finder, la création de dossiers, l’éjection et le montage automatique sur des disques NTFS virtuels. Les essais sur disque USB physique, la demande d’accès administrateur, le lancement à l’ouverture de session et la relecture sous Windows restent à faire.

## Installation

1. Quitte l’ancienne version, ouvre **NTFS-Writer.dmg** et glisse **NTFS Writer** dans **Applications**.
2. Éjecte l’image d’installation et ouvre l’app. Le globe en haut à droite permet de choisir **Suivre macOS**, **English** ou **Français**. L’anglais est utilisé si la langue du Mac n’est pas disponible.
3. Avant de connecter ton disque, clique sur **Tester le Finder**. L’app crée un disque NTFS virtuel de 64 Mo, écrit un fichier, vérifie que le Finder dispose d’un volume en écriture, éjecte le volume puis relit le fichier via macOS.

La bêta est signée localement. Elle n’a pas de signature Developer ID ni de notarisation Apple. Si macOS bloque la première ouverture, consulte [les recommandations d’Apple](https://support.apple.com/fr-fr/102445) et [les empreintes SHA-256](https://github.com/BackPackerDz/ntfs-writer/releases/tag/v0.3.0-beta.1). Si tu fais confiance à ce téléchargement, cherche **Ouvrir quand même** dans **Réglages Système → Confidentialité et sécurité** après un premier essai. Si macOS signale un fichier endommagé ou malveillant, arrête-toi. Garde les protections du Mac activées.

## Utiliser le Finder

1. Branche ton disque NTFS de confiance et ferme les fichiers ouverts dessus. Dans l’onglet **Finder**, choisis **Activer l’écriture** à côté du bon disque.
2. Choisis **Activer et mémoriser** pour le retrouver automatiquement ou **Activer cette fois**. Le disque disparaît quelques instants. macOS peut demander une autorisation à chaque connexion.
3. Attends **Lecture et écriture dans le Finder**. Clique sur **Afficher dans le Finder**, puis double-clique sur l’icône du disque. Tu peux aussi utiliser **⇧⌘C** dans le Finder pour afficher les volumes de l’ordinateur. Utilise **⌘C** et **⌘V**, glisse des fichiers, crée des dossiers ou renomme-les. **Une suppression peut être définitive et ne pas passer par la corbeille.**
4. Attends la fin des copies. Éjecte avec **⌘E** dans le Finder ou avec le bouton de l’app. Attends la confirmation de fin d’écriture avant de débrancher et pense à éjecter les autres partitions du même disque.

Fermer la fenêtre laisse l’app dans la barre des menus. Tu peux cocher **Accès automatique → Ouvrir au démarrage**. Le montage automatique fonctionne tant que l’app tourne. **Oublier** s’applique à la prochaine connexion. Si aucun identifiant stable n’est lisible, seule l’activation ponctuelle est proposée. Deux disques clonés peuvent avoir le même identifiant.

## À savoir

- Le mode Finder utilise le client NFS de macOS et une connexion privée sur le Mac, sans port réseau ouvert. Les fichiers sont écrits sur le disque NTFS. macOS affiche un volume réseau. Windows peut montrer des fichiers de métadonnées `._`. L’exécution de programmes sur ce volume est désactivée.
- Pour vérifier chaque fichier par SHA-256, utilise **Copie vérifiée** avec un disque encore en lecture seule. Si nécessaire, oublie le disque, éjecte-le puis rebranche-le. Glisse les fichiers dans l’app et confirme le nouveau dossier. Ce mode conserve les fichiers existants et ne copie ni les liens symboliques ni les métadonnées Mac.
- Les disques internes, les volumes BitLocker verrouillés et les disques déjà accessibles en écriture sont ignorés. En cas de refus, ferme les fichiers ouverts, vérifie le disque sous Windows puis arrête complètement Windows. Une interruption de l’écriture peut endommager les données.
- Pour désinstaller, désactive le démarrage automatique si nécessaire, éjecte les volumes, quitte l’application puis place-la dans la corbeille. Il n’y a aucun pilote séparé à retirer.
