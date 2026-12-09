<div align="center">
  <img src="assets/logo.png" alt="PureVideo" width="76" />
  <h1>PureVideo</h1>
  <p>
    <img src="https://img.shields.io/badge/CONTINUED-E50914?style=for-the-badge" alt="Continued" />
  </p>
  <p>
    Aplikacja do streamingu filmów, seriali i animacji na urządzenia mobilne oraz Android TV, zbudowana w oparciu o Flutter. Projekt bazuje na oryginalnym PureVideo oraz późniejszym forku, rozwijając aplikację dalej wraz z aktualizacjami źródeł, poprawkami odtwarzacza i wsparciem bieżących serwisów.
  </p>
</div>

## Twórcy

- **[majusss](https://github.com/majusss)** – pierwotny twórca projektu PureVideo  
  Architektura bazowa, odtwarzacz, obsługa kont i historia oglądania.
- **[xxXigmatXxx](https://github.com/xxXigmatXxx)** – twórca forka bazowego  
  Interfejs pod telefon i Android TV, natywne resolvery w Darcie, Źródła dodatkowe, mechanizm OTA.
- **[neronreal](https://codefloe.com/neronreal)** – twórca **PureVideo - Continued**  
  Utrzymanie projektu, poprawki odtwarzania Byse/CDA/Vidneo, integracja Bajeczki24 i dalszy rozwój.

## Najważniejsze funkcje

- Agregacja treści z wielu źródeł (Obejrzyj, Ekino, Docchi, Bajeczki24 oraz Źródła dodatkowe)
- Dedykowany interfejs dla telefonów oraz Android TV (nawigacja pilotem D-pad)
- Wbudowany odtwarzacz wideo oparty o MediaKit z obsługą napisów, wielu ścieżek audio, PiP oraz Cast
- Historia oglądania i automatyczne wznawianie od ostatniego momentu
- Wyszukiwanie filmów i seriali w jednym miejscu
- Lokalny cache okładek i szybkie uruchamianie
- Powiadomienia o nowych wersjach z GitHub Releases (OTA)

## Architektura

### Technologie główne

- **Flutter** – framework aplikacji (Android / Android TV)
- **BLoC Pattern** – zarządzanie stanem aplikacji
- **GetIt** – kontener dependency injection
- **Go Router** – nawigacja między ekranami

### Bazy danych i storage

- **Hive** – lokalna baza NoSQL do historii oglądania i ustawień
- **Flutter Secure Storage** – bezpieczne przechowywanie danych logowania i tokenów

### Multimedia i sieć

- **MediaKit** – natywny odtwarzacz wideo obsługujący HLS, DASH i bezpośrednie strumienie MP4
- **Dio** – klient HTTP z obsługą interceptorów i ciasteczek
- **Flutter InAppWebView** – obsługa wyzwań anty-bot i zapasowego odtwarzacza webowego

### Monitoring i analityka

- **Firebase Analytics** – podstawowa analityka użytkowania
- **Firebase Crashlytics** – automatyczne raportowanie błędów
