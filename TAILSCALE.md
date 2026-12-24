# Kleintje 1.3 via Tailscale

Installeer op beide Android-telefoons de nieuwe APK over versie 1.2. Verwijder de oude app niet. Installeer ook [Tailscale](https://play.google.com/store/apps/details?id=com.tailscale.ipn) op beide toestellen. Meld je op de eerste telefoon aan en nodig de andere ouder via [Users](https://login.tailscale.com/admin/users) uit voor hetzelfde privénetwerk. Gebruik ieder een eigen account. Geef elke telefoon toestemming voor de VPN-verbinding. Controleer of beide apparaten online staan. Gebruik een apart netwerk voor het gezin als je bestaande netwerk toegang tot andere privéapparaten geeft. Volg de [Tailscale-handleiding](https://tailscale.com/docs/how-to/quickstart).

## Alleen twee telefoons

1. Open op telefoon 1 in Tailscale de gegevens van dit toestel. Kopieer het IPv4-adres dat begint met 100. Gebruik geen openbaar mobiel IP-adres.
2. Open Kleintje en kies **Zorg → Samen zorgen → Telefoon 1 • Code maken** of **Koppelcode tonen** bij een bestaande koppeling. Selecteer het juiste adres of kies **Tailscale-adres invoeren** en plak het.
3. Kopieer de volledige Kleintje-code privé naar de andere ouder. De code bevat een geheime sleutel die volledige toegang geeft. Het netwerkadres alleen is geen koppelcode.
4. Kies op telefoon 2 **Zorg → Samen zorgen → Telefoon 2 • Code invoeren** of **Adres bijwerken**. Plak de code. Ga op beide telefoons naar Vandaag.
5. Test met wifi uit op één telefoon en mobiele data aan. Maak op de andere telefoon onder Zorg een tijdelijke notitie. Controleer binnen enkele seconden de notitie en het tijdstip van de laatste uitwisseling. Verwijder de notitie weer.

Beide apps moeten tegelijkertijd open zijn om uit te wisselen. Tailscale bewaart geen dagboek voor later. Na ongeveer twintig seconden zonder uitwisseling verschijnt een waarschuwing. Meldingen op een telefoon zonder recente gegevens kunnen achterlopen. Bij problemen controleer je de VPN, eventuele andere VPN-apps en of Tailscale inkomende TCP-verbindingen naar telefoon 1 op poort 39571 toestaat. Open geen poorten op je router.

## Optioneel met een eigen computer die aan blijft

Gebruik deze modus als je wilt dat één ouder zonder de andere telefoon kan lezen en schrijven. De computer moet beschikbaar zijn en de app heeft een verbinding nodig om gedeelde wijzigingen op te slaan. De andere telefoon leest wijzigingen bij het openen of verversen. Er worden geen pushmeldingen naar gesloten apps gestuurd.

1. Installeer Tailscale en Python 3.11 of hoger op een vertrouwde computer in hetzelfde Tailscale-netwerk. Gebruik een privémap met schrijfrechten voor de uitgepakte bestanden. Beperk toegang tot de server tot het gezin.
2. Start vanuit die map in een terminal `python3 tailscale_server.py` (Windows met Python Launcher gebruikt `py -3 tailscale_server.py`). Laat deze terminal open. De server luistert alleen op 127.0.0.1. Na een herstart moet het proces opnieuw gestart worden.
3. Voer in een tweede terminal `tailscale serve --bg http://127.0.0.1:39572` uit op een apparaat zonder bestaande Serve-configuratie op 443. Volg zo nodig de instructies voor HTTPS. Gebruik [Tailscale Serve](https://tailscale.com/docs/reference/tailscale-cli/serve), geen publiek toegankelijke Funnel. Controleer met `tailscale serve status`. Kopieer het getoonde HTTPS-adres dat eindigt op .ts.net. Deze server biedt alleen de API voor de APK, geen webpagina.
4. Als jullie al rechtstreeks gekoppeld zijn, synchroniseer beide dagboeken nog één keer en verbreek daarna de koppeling op beide telefoons. De lokale kopieën blijven staan. Controleer of telefoon 1 alle gewenste gegevens heeft.
5. Kies op beide toestellen **Zorg → Samen zorgen → Eigen Tailscale-server** en vul hetzelfde HTTPS-adres in. Kies alleen op telefoon 1 **Gezin starten**. Het dagboek van telefoon 1 wordt naar de server gekopieerd. Kies daarna onder Samen zorgen **Ouder uitnodigen**. Kies op telefoon 2 **Ik heb een code** en plak de eenmalige code binnen 15 minuten. De lokale gegevens van telefoon 2 worden niet automatisch samengevoegd.
6. Test een notitie met de tweede telefoon uitgeschakeld. Open die telefoon daarna en controleer de notitie.

De server is een testversie. Het SQLite-bestand family.sqlite bevat leesbare dagboekgegevens. Beveilig de computer en de back-ups. Gebruik bij voorkeur schijfversleuteling. De beheerderstoegang is gekoppeld aan de installatie op telefoon 1. Er is geen accountherstel. Gebruik eerst testgegevens. Vertrouw voor medische of tijdkritische beslissingen niet uitsluitend op de app.
