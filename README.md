# Kleintje

[Download de nieuwste APK](https://github.com/FlorisP/Reintje/releases/latest/download/Kleintje.apk) · [Alle builds en installatie-informatie](https://github.com/FlorisP/Reintje/releases)

Na elke geslaagde build op `main` verschijnt de APK onder Releases. Log in bij GitHub voor toegang. Een release met `test` in de naam installeert een aparte app met een tijdelijke sleutel. Laat de bestaande Kleintje-app staan.

Nieuw in 2.0 — zie [Supabase instellen](SUPABASE.md) en reintje.sql voor de standaardkoppeling op Android. De oudere wifi- en Tailscale-opties staan onder Andere verbinding.
Een Nederlandstalig babydagboek met een slapend vosje. De app is bedoeld voor één baby per installatie.

## Ontwikkelen met versie 2.0.1

Voer `flutter pub get`, `flutter test` en `flutter run` uit. Voor de gedeelde modus volg je [Supabase instellen](SUPABASE.md). Vul de projectgegevens in de app in of geef bij het bouwen de opties `--dart-define=REINTJE_PROJECT_URL=...` en `--dart-define=REINTJE_PROJECT_KEY=...` mee. Gebruik uitsluitend de publieke sleutel. De database en Android-ondertekeningssleutel blijven buiten Git.

## Eerdere Android-koppeling via wifi (1.2)

Lees [Installeren](INSTALLEREN.md) voor de rechtstreekse koppeling van twee Android-telefoons. Standaard wisselen de apps gegevens uit via TCP 39571 met AES-GCM uit het pakket cryptography. Telefoon 1 luistert en telefoon 2 start het contact. Beide bewaren lokaal het samengevoegde dagboek. De webversie en mobiele builds met REINTJE_SERVER gebruiken de afzonderlijke servermodus die hieronder wordt beschreven.

Voor een ondertekende eigen release gebruik je JDK 17, Android SDK 35 en 34 en NDK 27.0.12077973. Stel REINTJE_SIGNING_DIR in op een privémap met je eigen reintje.jks (alias reintje) en een bestand pass met het bijbehorende wachtwoord. Bewaar die map buiten de broncode. Voer flutter pub get en flutter build apk --release uit. Een eigen sleutel kan de meegeleverde APK niet bijwerken.

## Starten

Gebruik Flutter 3.32.8 met Dart 3.8.1 of een compatibele versie. Voer in de projectmap de volgende opdrachten uit.

```sh
flutter pub get
flutter test
python3 -m unittest discover -s test -p "*_test.py"
flutter build web --no-web-resources-cdn --pwa-strategy=none
python3 server.py
```

Gebruik voor Android of iOS de apparaatnaam uit `flutter devices` in plaats van chrome. Voor iOS is macOS met Xcode vereist. Gebruik voor distributie een eigen app-ID en ondertekening.

Open http://localhost:3000 in een moderne browser. Gebruik Python 3.11 of hoger. Voor alleen het lokale dagboek volstaat ook `flutter run -d chrome`. De server gebruikt standaard poort 3000 en een SQLite-bestand naast server.py. Met PORT en REINTJE_DB kun je beide aanpassen. Voor een mobiele build met delen geef je `--dart-define=REINTJE_SERVER=https://jouw-eigen-domein.nl` mee aan Flutter. Zonder deze instelling ondersteunt de mobiele app directe koppeling.

## Nieuwe mogelijkheden

- De maan bovenin schakelt **nachtmodus** in en uit. De voorkeur blijft op dit apparaat staan.
- Tik op de microfoon en op **Luisteren**. Zeg bijvoorbeeld “80 ml”, “slapen” of “poepluier”. Controleer en bevestig het resultaat. De spraakdienst van browser of telefoon kan audio extern verwerken. Zonder microfoon kun je de opdracht typen.
- Open **Voorraad** om een portie afgekolfde melk met kolftijd in koelkast of vriezer te registreren. Tik op een portie om die te verplaatsen, deels te gebruiken of weg te gooien. Registreer gedronken melk afzonderlijk. De voorraad geeft geen houdbaarheidsadvies.
- Onder **Zorg** staat de overdracht met laatste voeding, luier, slaap, dagtotaal en eventuele actieve fles. Ouders kunnen een notitie toevoegen. Met Kopiëren komt de tekst op je klembord.
- Kies **Zorg → Consultatiebureau** voor een pdf met dagtotalen van 7, 14 of 30 dagen. De export blijft buiten het dagboek bestaan.
- Zet **Zorg → Flesmeldingen** per toestel aan. Op Android kan de app toestemming vragen voor exacte alarmen. Zonder toestemming kan het langer duren. Op iOS worden lokale meldingen ingepland. Op het web moet de pagina open blijven en moet de browser meldingen ondersteunen. Een apparaat dat geen verbinding heeft of waarop de app niet actief is, krijgt wijzigingen van een andere ouder pas bij de volgende synchronisatie. Een eerder geplande melding kan daardoor achterhaald zijn. Controleer altijd de tijd zelf.

## Samen zorgen in de servermodus

1. Kies **Zorg → Samen zorgen → Gezin starten**. Dit zet een kopie van je lokale dagboek op de server. Het lokale dagboek blijft apart staan. De eerste browser of installatie heeft de beheerderssleutel.
2. Kies opnieuw **Samen zorgen** en nodig een ouder of oppas uit. De code is eenmalig en 15 minuten geldig. Deel hem privé. Gebruik op het tweede apparaat dezelfde server en kies **Ik heb een code**. De code geeft geen toegang tot een afgeschermde cloudomgeving.
3. Een ouder kan registreren, corrigeren, notities en voorraad beheren en rapporten maken. Een oppas krijgt 12 uur toegang en ziet gegevens vanaf 24 uur voor het koppelen, de lopende timers en het dagminimum. Een oppas kan nieuwe registraties maken en timers bedienen. Notities, voorraad, beheer, verwijderen en rapporten zijn afgeschermd.
4. Met **Toegang intrekken** vervallen alle andere koppelingen en codes. **Gezin opheffen** verwijdert het gedeelde dagboek en brengt de beheerder terug naar het oude lokale dagboek. Reeds gekopieerde informatie kan niet op afstand worden gewist.

De app peilt de server ongeveer elke vijf seconden als het hoofdscherm actief is. Wijzigingen vereisen een verbinding. Bij gelijktijdige wijzigingen wordt de tweede niet toegepast. Controleer na een fout steeds het dagboek en voer ontbrekende registraties opnieuw in.

## Dagelijks gebruik

- Tik op **Flesje** zodra je kunstvoeding hebt bereid. Tik bij het eerste sabbelen op **Eerste slok nu**. Vul na afloop de werkelijk gedronken hoeveelheid in. Die telt mee op de dag van de eerste slok. Sluit een ongebruikte fles af met **Weggooien zonder voeding**.
- Gebruik **Gedronken melk toevoegen** voor andere voedingen in ml. Gebruik het dagboek om een tijdstip op een andere datum te kiezen.
- **Slapen** start de slaaptimer. Tik op **Wakker** om te stoppen. De dagtotalen verdelen de slaap over lokale kalenderdagen. Het dagboek toont de volledige duur van een dutje.
- Bij **Luier** telt een gecombineerde luier voor zowel plas als poep.
- Tik op een registratie om tijden te bekijken of een fout te verwijderen. Voeg de juiste registratie toe in **Dagboek**.
- Via de schuifjes rechtsboven kun je een dagminimum instellen, uitschakelen of het dagboek wissen.

## Veilig gebruik

Gebruik de timer uitsluitend voor direct aangeboden, vers bereide kunstvoeding op kamertemperatuur. De app hanteert als voorzichtige eigen grenzen één uur vanaf bereiden en dertig minuten vanaf de eerste slok, waarbij de vroegste grens geldt. Dit is geen garantie voor houdbaarheid. Volg de bereidings- en bewaarinstructies op de verpakking en het advies van je zorgverlener. Gooi restjes direct na afloop weg. Gebruik deze timer niet voor afgekolfde, gekoelde of opnieuw opgewarmde melk. Bij vergeten starttijden kun je niet op de aftelklok vertrouwen. De app gebruikt de apparaatklok. Meldingen kunnen vertraagd zijn of uitblijven.

De suggesties zijn algemene aandachtspunten. Gebruik een persoonlijk afgesproken voedingsdoel. Dwing een baby nooit om een fles leeg te drinken. Raadpleeg bij twijfel een arts. Zie ook [Voedingscentrum](https://www.voedingscentrum.nl/) voor informatie over flesvoeding en [Thuisarts](https://www.thuisarts.nl/) voor informatie over ziekteverschijnselen.

## Privacy en testomgeving

Gebruik in deze ontwikkelversie alleen fictieve testgegevens. Lokale gegevens en toegangssleutels staan in shared_preferences, op het web per browser en webadres. Wie het toestel ontgrendeld heeft, kan toegang krijgen. Verwijderen van app- of browsergegevens kan lokaal gegevensverlies veroorzaken, ook verlies van de enige beheerderstoegang. Er is geen accountherstel.

De server is een testserver voor een vertrouwde, afgeschermde omgeving. Publiceer hem niet rechtstreeks op internet. Geef alleen bevoegde testers netwerktoegang en gebruik HTTPS voor gebruik buiten localhost. De server bewaart gedeelde dagboeken in SQLite zonder extra versleuteling en controleert toegang via willekeurige sleutels. De serverbeheerder kan de gegevens lezen. Voor productie zijn onder meer toegangsbeheer op infrastructuurniveau, beveiligde sleutelopslag, herstel, bewaartermijnen, privacybeoordeling en controle op echte telefoons nodig.
