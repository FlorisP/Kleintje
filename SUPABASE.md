# Kleintje op twee Android-telefoons

[Databasemigraties en GitHub-controles](supabase/README.md)

## Voor je begint

Alleen de beheerder maakt een Supabase-account voor het project. De app meldt ieder toestel anoniem aan. Tailscale, een eigen server, een e-mailadres per ouder en een wachtwoord per ouder zijn niet nodig. Toestellen hebben internet nodig om gedeelde gegevens op te halen of aan te passen.

Installeer op beide telefoons dezelfde APK over 1.2 of 1.3. Verwijder de bestaande app niet. Android kan tijdelijk toestemming vragen om de APK vanuit Downloads te installeren. Trek die toestemming na installatie weer in. Laat Play Protect aan.

**Al rechtstreeks gekoppeld via wifi of Tailscale?** Open eerst beide apps, laat ze synchroniseren en controleer de beide dagboeken. Verbreek vervolgens op beide toestellen de oude koppeling onder Zorg → Samen zorgen. De lokale kopieën blijven staan. Gebruik het toestel met het volledige dagboek als eerste telefoon. Alleen dat dagboek wordt gekopieerd. De tweede telefoon houdt zijn lokale gegevens apart. Als je een centrale Tailscale-server gebruikte, blijven de gegevens op die server. Deze versie importeert ze niet automatisch.

## Gedeeld Supabase-project

Kleintje gebruikt het bestaande project **[Projects](https://supabase.com/dashboard/project/fgqrqjhbviavntvhyrol)**. De app gebruikt de project-URL en de publiceerbare sleutel. Een wijziging van de weergavenaam verandert de URL niet. Zijn de telefoons al gekoppeld? Laat de koppeling staan. Je hoeft het SQL-script bij een naamswijziging niet opnieuw uit te voeren.

Vanaf versie 2.2.1 gebruikt de app `public.kleintje_sync`. Het script `kleintje.sql` hernoemt bij een upgrade het bestaande schema in één transactie. Het oude API-adres is verwijderd. Gebruik voor synchronisatie op beide telefoons minimaal versie 2.2.1. De dagboeken blijven in dezelfde tabellen staan.

### Een andere app toevoegen

- Geef elke app een eigen schema en unieke functienamen. Laat `kleintje_private` en `public.kleintje_sync` voor Kleintje intact. Voer alleen de migraties van de nieuwe app uit.
- Geef alleen de benodigde rechten. Zet RLS aan op tabellen en controleer per gebruiker wie bij welke gegevens mag. Test met een gebruiker zonder toegang. Een schema of een eigen publiceerbare sleutel per app biedt op zichzelf geen toegangscontrole.
- Alle apps delen Supabase Auth, de aanmeldinstellingen en de capaciteit van het project. Ook anonieme sessies krijgen de rol `authenticated`. Controleer daarom lidmaatschap of eigendom. Gebruik per app aparte sessieopslag als webapps dezelfde browseropslag delen.
- Houd beheersleutels buiten apps. Geef alleen vertrouwde beheerders projecttoegang. Kies een apart project als apps afzonderlijke beheerders, gebruikersbestanden of beveiligingsinstellingen nodig hebben.

## Eenmalige installatie in een leeg project

1. Open het bedoelde project in het [Supabase-dashboard](https://supabase.com/dashboard). Bewaar het databasewachtwoord veilig buiten de app.
2. Open Authentication → Sign In / Providers. Zoek **Anonymous Sign-Ins**, schakel deze optie in en sla op. Laat nieuwe aanmeldingen toe. De app ondersteunt geen CAPTCHA op de aanmelding.
3. Open SQL Editor → New query. Kopieer het volledige bestand kleintje.sql, plak het in het lege venster en klik op Run. De melding “Success. No rows returned” is normaal. Het script maakt een privéschema, drie tabellen en de functie public.kleintje_sync aan. De tabellen zijn niet direct toegankelijk voor de app. Je hoeft geen Realtime-tabellen aan te zetten.
4. Zoek via Connect of Project Settings de **Project URL** en onder API Keys de **Publishable key**. Gebruik de URL die eindigt op .supabase.co en de sleutel die begint met sb_publishable_. Gebruik geen databasewachtwoord, service_role of sb_secret_ sleutel. De Data API moet aanstaan met public als toegankelijk schema. Houd kleintje_private privé.

## De telefoons koppelen

1. Kies op telefoon 1 **Zorg → Samen zorgen → Gezin starten**. Plak de Project URL en de publishable key. Controleer het projectadres en bevestig. Het bestaande lokale dagboek gaat als kopie naar Supabase.
2. Kies opnieuw **Zorg → Samen zorgen → Ouder uitnodigen**. Laat de QR-code zichtbaar.
3. Kies op telefoon 2 **Zorg → Samen zorgen → QR-code scannen**. Geef cameratoegang en scan de code op telefoon 1. Controleer het projectadres en bevestig. Zonder camera kun je de volledige uitnodiging privé kopiëren en plakken.
4. De uitnodiging is één keer bruikbaar en verloopt na 15 minuten. Een nieuwe uitnodiging voor dezelfde rol maakt de vorige ongeldig. Een oppas krijgt 12 uur toegang tot recente gegevens.
5. Test met een tijdelijke notitie onder Zorg. Sluit invoervensters en wacht enkele seconden. Controleer op de andere telefoon of de notitie verschijnt en verwijder die daarna. Probeer ook met één telefoon op mobiele data.

## Dagelijks gebruik en privacy

Het gedeelde dagboek wordt ongeveer elke vijf seconden bijgewerkt als de app open is op een hoofdscherm. Bij gelijktijdige wijzigingen kan de tweede invoer worden geweigerd. Controleer de laatste gegevens en probeer opnieuw. Bij verbindingsverlies zijn gedeelde wijzigingen niet beschikbaar. Flesmeldingen worden lokaal gepland. Een gesloten app ontvangt geen pushbericht van de andere ouder. Controleer altijd de tijden zelf.

Wie het project beheert, kan het dagboek in de database lezen. Gebruik een apart privéproject, beveilig je beheerdersaccount en telefoons en deel geen uitnodigingen in groepen. De sessiesleutel staat in beveiligde apparaatopslag. Het lokale dagboek staat in de privéopslag van de app. Dit is een testversie. Begin met fictieve gegevens. Een openbare distributie vraagt aanvullende bescherming tegen misbruik van anonieme aanmelding en een privacybeoordeling.

**Bewaar telefoon 1 en wis de appgegevens niet.** Anonieme toegang heeft geen wachtwoordherstel. Een tweede ouder kan met een nieuwe uitnodiging van de beheerder opnieuw aansluiten. Verlies van het beheerderstoestel kan handmatig herstel in Supabase nodig maken. Gezinsbeheer → Toegang intrekken beëindigt alle andere koppelingen en open uitnodigingen. Gezin opheffen verwijdert het gedeelde dagboek. Dit herstelt alleen de oorspronkelijke lokale kopie.

## Problemen oplossen

- Geen optie Gezin starten? Controleer of een oudere koppeling nog actief is. Bij een al gekozen eigen server kun je via Samen zorgen naar de telefoonkoppeling teruggaan.
- Aanmelding mislukt? Controleer het project, Anonymous Sign-Ins, de openbare sleutel en of het project actief is. Wacht bij te veel aanmeldingen even met opnieuw proberen.
- Databasefunctie ontbreekt? Voer kleintje.sql uit in hetzelfde project en controleer of de Data API actief is.
- QR-code verlopen? Maak op telefoon 1 een nieuwe uitnodiging en scan deze direct.
