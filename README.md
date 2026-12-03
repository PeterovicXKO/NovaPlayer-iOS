# Nova Player für iPhone

IPTV-Player für eigene Playlists (M3U-Link oder Xtream-Zugang) – Live-TV, Filme, Serien,
Favoriten, Weiterschauen, Tonspur- und Untertitelwahl. Die App enthält keine Inhalte.

## Installieren (ohne App Store)

1. `NovaPlayer.ipa` unter **Releases** herunterladen.
2. Am PC mit **Sideloadly** oder **AltStore** und der eigenen Apple-ID auf das iPhone laden.
3. Am iPhone: Einstellungen → Allgemein → VPN & Geräteverwaltung → Apple-ID vertrauen.

Mit kostenloser Apple-ID läuft die Signatur 7 Tage, danach am PC erneuern.

## Bauen

Der Build läuft in GitHub Actions (`.github/workflows/build.yml`): XcodeGen erzeugt das Projekt,
CocoaPods lädt MobileVLCKit, danach Unit-Tests, ein Durchlauf im iPhone-Simulator gegen einen
nachgebauten Anbieter (`ci/mock_server.py`) und die unsignierte IPA.
