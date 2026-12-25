# Databasemigraties voor Kleintje

De bestanden in [migrations](migrations/) beschrijven alleen het Kleintje-deel van het gedeelde Supabase-project **Projects**. De eerste vier bestanden hebben dezelfde versies, namen en SQL als de vier eerder uitgevoerde migraties. De oude naam staat in de historische stappen. De laatste stap verwijdert de oude API.

## Een wijziging voorbereiden

1. Controleer de laatst uitgevoerde versie van **het hele project**, ook de migraties van andere apps. Kies een nieuwe, unieke UTC-tijdstempel na die versie.
2. Voeg een bestand toe met de naam `YYYYMMDDHHMMSS_kleintje_omschrijving.sql`. Bewaar bestaande migraties ongewijzigd. Gebruik volledig gekwalificeerde namen in `kleintje_private` en beperk publieke functies tot de Kleintje-API. Gebruik geen productiegegevens of geheimen.
3. Werk ook [kleintje.sql](../kleintje.sql) bij voor een losse installatie. Schrijf een test voor de wijziging in [test_supabase.mjs](../tool/test_supabase.mjs).
4. Draai vanuit de repository met Node.js 24 de onderstaande opdrachten. Open daarna een pull request en controleer de uitvoering van **Kleintje database** in GitHub Actions.

```sh
npm ci --prefix tool --ignore-scripts
npm test --prefix tool
```

GitHub test pull requests en pushes naar main met relevante wijzigingen. Je kunt de controle ook handmatig starten. PGlite draait PostgreSQL in het geheugen met een vereenvoudigde Auth-omgeving. De test vergelijkt de tabellen, kolommen, constraints, indexen en functies met het installatiescript. Hij controleert ook toegangsrechten, gezinskoppeling, conflicten en de oppasrol. Deze test dekt geen netwerkverkeer of echte Supabase-aanmeldingen.

## Uitrollen naar Projects

De workflow heeft geen productieverbinding. Een groene test wijzigt de gedeelde database niet. Pas na beoordeling uitsluitend de nieuwe migratie toe en controleer de geregistreerde versie en de toegangsrechten. Voer de vier historische bestanden niet opnieuw uit.

Supabase houdt één migratiegeschiedenis per project bij in `supabase_migrations.schema_migrations`. Zodra meerdere repositories migraties aanleveren, moeten versies en volgorde centraal worden afgestemd. Gebruik voor automatische uitrol één centrale migratierepository of een gezamenlijke pipeline met de volledige historie. Start geen onafhankelijke `supabase db push` vanuit afzonderlijke app-repositories naar Projects en pas de gedeelde historie niet aan om ontbrekende bestanden te omzeilen.
