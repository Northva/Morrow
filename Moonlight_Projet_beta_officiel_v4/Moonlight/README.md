# Moonlight

Lanceur Minecraft Java (connexion Microsoft officielle, instances, modpacks, packs de ressources).

## Utiliser

| Je veux...                         | Je fais...                                                |
|------------------------------------|-----------------------------------------------------------|
| Tester tout de suite               | Double-clic sur `Lancer_Moonlight.bat`                    |
| Obtenir une vraie application .exe | Double-clic sur `Build.bat` -> `dist\Moonlight\Moonlight.exe` |

`Build.bat` utilise le compilateur integre a Windows. Au premier passage il telecharge WebView2
(le composant qui affiche l'interface **dans la fenetre de Moonlight**, pas dans un navigateur) : il faut donc Internet
une fois. WebView2 est deja present sur Windows 11 et sur la plupart des Windows 10 a jour.
Si WebView2 est absent, Moonlight.exe retombe sur une fenetre Edge en mode application.
`Lancer_Moonlight.bat` reste un simple test : lui ouvre toujours Edge.
Pour deplacer l'application, copie tout le dossier `dist\Moonlight` (ou envoie `dist\Moonlight.zip`).
**Moonlight.exe doit rester a cote du dossier `app`.**

## Organisation

```
Moonlight/
  Build.bat                 cree l'application (.exe + ZIP)
  Lancer_Moonlight.bat      lance sans compiler
  launcher/Launcher.cs      le programme qui devient Moonlight.exe (fenetre WebView2 + moteur)
  launcher/get-webview2.ps1 telecharge WebView2 pour Build.bat
  app/
    Moonlight.ps1           point d'entree : serveur local + fenetre
    moonlight.ico           icone
    lib/                    le moteur, un fichier par role (charges dans l'ordre 01, 02, 03...)
      01-Core.ps1             reglages et petits outils
      02-Network.ps1          telechargements
      03-Versions.ps1         liste des versions Minecraft
      04-Java.ps1             installation automatique de Java
      05-Libraries.ps1        bibliotheques, natives, assets
      06-Loaders.ps1          Fabric / Forge / NeoForge
      07-Auth.ps1             connexion Microsoft / Xbox / Minecraft
      08-Instances.ps1        liste des instances
      09-Launch.ps1           demarrage du jeu
      10-Packs.ps1            Modrinth / CurseForge
      11-Api.ps1              actions appelees par l'interface + serveur
    web/                    l'interface
      index.html
      css/style.css
      js/  bridge, core, nav, instances, play, discover, theme, boot
```

Ajouter une fonction au moteur : cree un fichier `app\lib\12-MonFichier.ps1`, il sera charge automatiquement.

## Connexion au compte Minecraft

Bouton **Se connecter** en haut a gauche : un code s'affiche, une page Microsoft s'ouvre dans ton navigateur, tu saisis le code.
La session est gardee (chiffree pour ton compte Windows, fichier `%APPDATA%\.moonlight\account.dat`) : plus besoin de
se reconnecter a chaque fois. Cliquer sur ton pseudo deconnecte.

Moonlight utilise par defaut l'identifiant public du lanceur Minecraft officiel. Si Mojang le refuse (erreur 403),
cree ta propre application Azure (comptes personnels, "client public"), fais-la approuver par Mojang
(formulaire "Minecraft API access" sur aka.ms/mce-reviewform), puis ecris son identifiant dans
`%APPDATA%\.moonlight\msa-client-id.txt`.

## Donnees

Comme avant, tes instances, Java et fichiers du jeu sont dans `%APPDATA%\.moonlight`.
Rien n'est perdu en passant de l'ancien .bat a cette version.

## Important : encodage

Les fichiers `.ps1` sont en UTF-8 **avec BOM** (necessaire pour que PowerShell 5.1 lise bien les accents).
Si tu les modifies, enregistre-les dans le meme format (Bloc-notes : "UTF-8 avec BOM" ; VS Code : "UTF-8 with BOM").

## Installer comme une vraie application

Double-clic sur `Installer.bat` (accepte la demande administrateur) : Moonlight est compile puis
installe dans `C:\Program Files\Moonlight`, avec raccourcis (menu Demarrer + bureau) et entree dans
« Applications installees » pour le desinstaller. Les instances et mondes restent dans `%APPDATA%\.moonlight`.

## Modifier une instance et gérer ses mods

Bibliothèque > **Modifier** sur une instance : renommer, changer la version ou le loader, voir les mods,
les **activer/désactiver**, les **supprimer**, en **ajouter** (.jar), ouvrir le dossier `mods`
ou aller directement dans Découvrir > Mods pour cette instance.

## Publier une mise à jour pour tous les launchers (outil éditeur)

Double-clic sur `Outils_Editeur\Publier_Mise_a_jour.bat`. Le programme :
1. te demande la nouvelle version, les notes, et si la mise à jour est **obligatoire** ;
2. écrit `app\version.txt` et `app\update-url.txt`, compile Moonlight et crée `dist\Moonlight-<version>.zip` ;
3. **GitHub** : crée la release, envoie le zip et met à jour `update.json` dans ton dépôt (dépôt **public** requis) ;
   **ton propre site** : prépare `dist\publication\` (le zip + `update.json`) à envoyer toi-même.

Au premier lancement il te demande où héberger (GitHub : `COMPTE/DEPOT` + un jeton, gardé chiffré dans
`%APPDATA%\.moonlight-publisher`). Ensuite il suffit de relancer le .bat à chaque version.

Côté joueur : un bandeau « Moonlight X est disponible » apparaît (au démarrage ou via
Réglages > Vérifier les mises à jour) avec **Installer la mise à jour** (télécharge le zip, vérifie son empreinte
SHA-256 et remplace le dossier `app`) ou **Télécharger** (ouvre la page). `Moonlight.exe` ne peut pas se
remplacer pendant qu'il tourne : la nouvelle copie est déposée sous le nom `Moonlight.exe.new`.
Si Moonlight est installé dans `Program Files`, l'installation automatique demande les droits administrateur.

- `version` plus récente que celle du joueur : bandeau avec « Plus tard ».
- `minVersion` plus récente que celle du joueur : écran **obligatoire**.
- Un joueur dont Moonlight n'a pas encore d'adresse peut la coller dans Réglages > Mises à jour
  (le fichier `app\update-url.txt` fournit l'adresse par défaut aux nouvelles versions).

## Fond d'écran

Réglages > **Fond d'écran** : importer une image (PNG, JPG, WEBP, GIF, 20 Mo max), choisir une suggestion
(Aurore, Nébuleuse, Océan, Forêt, Coucher de soleil, Minuit, Sakura, Braise) et régler le « voile » pour garder le texte lisible.
L'image importée est copiée dans `%APPDATA%\.moonlight\wallpaper`.
