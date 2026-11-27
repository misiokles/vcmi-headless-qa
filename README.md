# VCMI headless QA — starter 0.1

Prywatne laboratorium VCMI, Debian 13 amd64. Punkt wyjścia: snapshot 3cc9920e0db5f3e53a46f5f90a1e0722cdb44c98. Workflow raz na tydzień (poniedziałek, 08:17 UTC), a także ręcznie. Brak nowego SHA lub wyłącznie zmiany dokumentacji: bez kompilacji. Pierwszy przebieg buduje aktualny develop. Zmiany poza dokumentacją traktujemy konserwatywnie jako potencjalnie istotne, nie jako dowiedziony wpływ na modding.

## Instalacja (Windows / GitHub Desktop)

1. Clone repository: misiokles/vcmi-headless-qa.
2. Skopiuj **zawartość** tego katalogu do sklonowanego repozytorium, łącznie z `.github` i `.gitignore`. Nie kopiuj starego archiwum 120 MB.
3. Commit to main (lub domyślnej gałęzi) i Push origin.
4. Na stronie repozytorium wybierz Actions → VCMI headless QA → Run workflow → Run workflow. Jeśli Actions są wyłączone, włącz je w Settings → Actions → General. Workflow wymaga możliwości użycia akcji checkout/upload/download i nadania `contents: write` wyłącznie zadaniu publikacji. Nie twórz PAT ani nie podawaj haseł.
5. Obejrzyj przebieg. Po sukcesie w Releases ukaże się `headless-<SHA>` z ZIP aktualizacji i SHA256SUMS.txt. W razie błędu pobierz `build-logs-*` z Artifacts. Poprzednie wydania nie są usuwane. Jeśli publikacja częściowo się nie powiedzie, sprawdź niekompletne wydanie i usuń je przed powtórzeniem (tylko niekompletne wydanie).

## Aktualizacja lokalnej paczki

Zachowaj oryginał 120 MB. Pobierz ZIP aktualizacji z Releases. Na Windows z Pythonem 3.11+ uruchom w katalogu repozytorium (podstaw pełne ścieżki i nazwę pliku):

```powershell
py -3 scripts/merge_environment.py "C:\VCMI\VCMI_1.8_Headless_Test_Environment.zip" "C:\VCMI\VCMI_Headless_Update_HASH.zip" "C:\VCMI\VCMI_Headless_Updated_HASH.zip"
```

Można także przekazać oba ZIP-y do ChatGPT do połączenia. Skrypt weryfikuje manifesty, zastępuje źródła, binaria, zależności i patche, zachowuje prywatne dane i źródła dawnych testów. Wynik nie nadpisuje starego pliku. Do nowego środowiska użyj **nowego katalogu restored**, nie poprzedniego. Na zgodnym Debianie 13 uruchom `bash scripts/restore_offline.sh` i `bash scripts/check_server.sh`. Dopiero wynik `All game content loaded` potwierdza inicjalizację gry.

## Ograniczenia wersji 0.1

- CI bez komercyjnych danych gry: sprawdza kompilację, --version, --help i ldd. Nie uruchamia dummy-run ani bitew/modów. Publikacja jest oznaczona jako build-only, nie pełne QA.
- Patche testowe pochodzą z pierwotnej paczki. Są stosowane tylko gdy pasują; jeżeli zmiana upstream rozwiązała problem w inny sposób, build kończy się błędem do ręcznego przeglądu. Patche nie są przeznaczone dla normalnej wersji gry.
- APT pobiera aktualne wersje oryginalnego zestawu pakietów. Jeżeli Debian lub VCMI zmieni zależności, trzeba zaktualizować listę. Nie jest to bitowo reprodukowalny build. Kompilacja w CI i odtworzenie offline to różne testy.
- Pierwszy rzeczywisty build na GitHub Actions jest jeszcze niezweryfikowany. Kontroluj wykorzystanie minut (prywatne repozytorium) i storage w Settings → Billing. Limit pojedynczej kompilacji: 180 min, 2 równoległe zadania Ninja. Brak cache w 0.1, aby najpierw uzyskać wiarygodny baseline.
- Pełne QA z VCMI Audit Toolkit: kolejny etap po pierwszej kompilacji i lokalnej inicjalizacji, najlepiej na prywatnym runnerze z własną legalną kopią danych. Nie publikuj danych gry, tokenów ani starych archiwów w repozytorium.
