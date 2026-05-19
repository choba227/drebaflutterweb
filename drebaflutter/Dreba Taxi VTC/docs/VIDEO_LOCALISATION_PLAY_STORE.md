# Vidéo YouTube – Localisation en arrière-plan (Play Store)

Google Play exige une courte vidéo (max 30 s) qui montre :
1. Le **communiqué** (texte affiché à l’utilisateur avant la demande de permission).
2. La **fonctionnalité** et pourquoi l’app a besoin de la localisation en arrière-plan.

---

## 1. Communiqué à afficher dans l’app (et dans la vidéo)

Avant de demander l’accès à la **position en arrière-plan**, l’app doit afficher un message clair. Utilisez ce texte (ou une variante) dans l’app **et** faites-le apparaître dans la vidéo :

> **Pourquoi la position en arrière-plan ?**  
> En tant que chauffeur, votre position est partagée avec le client pendant la course. Si vous utilisez une autre app (GPS, téléphone), Dréba continue d’envoyer votre position pour que le client voie votre arrivée en temps réel. Nous n’utilisons la position qu’à cette fin.

*(Si votre app n’affiche pas encore ce communiqué avant la demande de permission, ajoutez une boîte de dialogue ou un écran avec ce texte, puis le bouton « Autoriser » qui déclenche la demande système.)*

---

## 2. Scénario de la vidéo (environ 25–30 secondes)

### Plan 1 (0–5 s) – Le communiqué
- **À l’écran :** L’écran ou la boîte de dialogue avec le texte ci-dessus (communiqué visible par l’utilisateur).
- **Optionnel :** Voix off ou sous-titre : « Voici le message affiché avant de demander l’accès à la position en arrière-plan. »

### Plan 2 (5–12 s) – Contexte chauffeur
- **À l’écran :** App en mode chauffeur : carte avec position du chauffeur, ou écran « Course en cours ».
- **Optionnel :** Sous-titre ou voix off : « Le chauffeur partage sa position pendant la course. »

### Plan 3 (12–22 s) – App en arrière-plan
- **À l’écran :** Le chauffeur quitte l’app (bouton Home ou passage à une autre app, ex. Google Maps). L’app est en arrière-plan.
- Puis on revient brièvement sur l’app ou on montre un autre appareil / écran où le **client** voit la position du chauffeur qui se met à jour (carte ou écran « Suivi du chauffeur »).
- **Optionnel :** Sous-titre ou voix off : « Même en arrière-plan, la position reste partagée pour que le client suive l’arrivée. »

### Plan 4 (22–30 s) – Rappel final
- **À l’écran :** Retour sur le communiqué ou écran d’explication.
- **Optionnel :** Sous-titre ou voix off : « La localisation en arrière-plan sert uniquement à cela : partager la position du chauffeur pendant la course. »

---

## 3. Conseils techniques

- **Durée :** Rester sous 30 secondes (idéalement 25–28 s).
- **Format :** Capture d’écran du téléphone (ou émulateur) ; son optionnel.
- **YouTube :** Vidéo en « Non listée » (unlisted) si vous ne voulez pas la rendre publique ; le lien fonctionne pour Play Console.
- **Texte à l’écran :** Le communiqué doit être **lisible** (taille de police suffisante, contraste).

---

## 4. Lien à fournir dans Play Console

Une fois la vidéo uploadée sur YouTube, collez l’URL dans le champ prévu, par exemple :
`https://www.youtube.com/watch?v=XXXXXXXXX`
