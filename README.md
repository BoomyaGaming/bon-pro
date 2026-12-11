# Bon Pro — application Android dial lbonat, factures, stock w lkridi

Application l les distributeurs f lMghrib li kaybi3o sl3a b camion dialhom:
kaykhrjo lbon l client b imprimante ticket Bluetooth (58mm / 80mm), w les factures f A4 / A5.

## Chno katdir l'app

| Partie | Chno fiha |
|---|---|
| **Ventes** | Bon de livraison (BL) wla Facture (FA), numérotation automatique (BL-2026-0001…), remise, paiement f nefs lwe9t |
| **Impression** | Ticket 58mm / 80mm b Bluetooth (fransawiya + 3arbiya), A4 / A5 PDF (print wla partage WhatsApp) |
| **Facture** | ICE, RC, IF, Patente, RIB, HT / TVA / TTC, montant en lettres ("Arrêtée la présente facture…") |
| **Clients** | Kridi dial kol client, relevé de compte (ticket wla PDF), plafond crédit, paiements partiels |
| **Fournisseurs** | Achats (BA-…), dettes, paiements, relevé |
| **Stock** | Bzaf d dépôts w camions, stock f kol blassa, chargement camion (transfert), retour, ajustement, historique des mouvements |
| **Chèques / Effets (LCN)** | N°, banque, date d'échéance; "à encaisser" (clients) w "à payer" (fournisseurs); alertes retard / had simana; encaissé / impayé (ila tla3 impayé kayrje3 lkridi automatiquement) |
| **Rapport du jour** | Mabi3at kol camion, encaissements b mode de paiement, sl3a li tbā3t — w kaytprinta f ticket |
| **Sauvegarde** | Export (WhatsApp / Drive / email) w restauration |
| **Langue** | Interface b Français wla العربية |

Kolchi kaykhdem **bla internet** (base de données f telephone).

---

## Kifach tkhrej l'APK (bla ma tinstalli walo f PC) — b GitHub

1. Dir compte f **github.com** (gratuit).
2. Dir **New repository** → smiya: `bon-pro` → *Private* → Create.
3. Dkhel l repository → **Add file → Upload files** → jerr ga3 les fichiers dial had dossier (khassk tchouf `pubspec.yaml`, `lib/`, `assets/`, `tool/`, `.github/`) → **Commit**.
   > Dossier `.github` kayban mkhbbi f ba3d les PC. F Windows: Affichage → cocher "Éléments masqués".
4. Sir l onglet **Actions** → ghadi tchouf "Build APK" kaykhdem (~8-10 d9ay9).
5. Mnin ysali (✅), sir **Releases** (f limen dial repository) → telechargi **BonPro.apk** direct mn telephone.
6. F telephone: 7ell l APK → "Autoriser sources inconnues" → Installer.

Kol merra tbeddel chi haja f code w dir commit, GitHub kaykhrej APK jdid automatiquement.

## Ila bghiti tkhrejha f PC dialk

```bash
# Khassk Flutter (https://docs.flutter.dev/get-started/install) + Android Studio
bash tool/setup_android.sh
flutter pub get
flutter build apk --release
# L'APK: build/app/outputs/flutter-apk/app-release.apk
```
F Windows bla bash: `flutter create --platforms=android --org ma.bonpro --project-name bon_pro .`
w zid les permissions Bluetooth li f `tool/setup_android.sh` f `android/app/src/main/AndroidManifest.xml`.

---

## Awel isti3mal (premier démarrage)

1. **Paramètres** → 3emmer infos dial société (smiya, tel, ICE…) → Enregistrer.
2. F telephone: Réglages → Bluetooth → **appairer l'imprimante** (code ghaliban `0000` wla `1234`).
3. F l'app: Paramètres → **Choisir imprimante** → khtar 58mm wla 80mm → **Test impression**.
4. **Stock** → zid les dépôts w les camions dialk (kaynin déjà "Dépôt principal" w "Camion 1").
5. **Produits** → zid sl3a (smiya, smiya b l3arbiya, prix vente, prix achat, TVA).
6. **Nouvel achat** (mn fournisseur) l dépôt → kaydkhel stock. Wla **Ajuster stock** ila 3ndek stock déjà.
7. **Stock → Charger camion**: mn dépôt l camion.
8. **Nouvelle vente**: khtar client → camion → zid sl3a → paiement (espèces / chèque / effet…) → **Enregistrer + Imprimer**.

## Notes

- Les prix dial vente kaytsjlo **TTC**. F facture, l'app kat7seb HT w TVA automatiquement.
- Ila client ma khllesch kolchi, lba9i kaytzad f lkridi dialo. Paiement mn ba3d: Clients → client → **Nouveau paiement**.
- Ila chèque tla3 impayé: Chèques → chèque → **Marquer impayé** → lmontant kayrje3 f lkridi.
- Dir **sauvegarde** kol nhar wla kol simana (Paramètres → Exporter la sauvegarde → sifetha l rassek f WhatsApp wla Drive).
- Ticket kayt-imprima k image, donc l3arbiya katkhrej mzyana f ay imprimante ESC/POS (Xprinter, Goojprt, MTP-II, Sunmi…).
