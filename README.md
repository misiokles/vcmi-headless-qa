# VCMI Headless QA — Infrastructure 2.0

Prywatne laboratorium VCMI 1.8 na Debianie 13 amd64. Dane Heroes III pozostają poza repozytorium i poza GitHub Actions.

## Aktualizacja tygodniowa (po migracji na main)

1. Publiczny `misiokles/vcmi-mods-audit` wykonuje audyt w poniedziałek o 06:30 UTC.
2. Po kontroli kompletności i integralności audytu kończy się zadanie `Engine pin <pełny SHA>`.
3. Headless QA startuje w poniedziałek o 13:30 UTC (14:30 CET / 15:30 CEST). Odczytuje publiczne metadane poprawnego audytu z bieżącego tygodnia, bez PAT. Brak lub niejednoznaczność pin oznacza błąd, nie kompilację losowego develop.
4. Jeżeli istnieje już aktualne wydanie v2 dla tego SHA, kompilacja jest pomijana. Starsze wydania bez testera nie są uznawane za aktualne.
5. Standardowy build obejmuje vcmiserver, natywny tester generic_driver, biblioteki, źródła i patche. Edytor oraz Qt są opcjonalne. CI sprawdza również zależności po rozpakowaniu w świeżym Debianie bez sieci.
6. Produkcyjne wydania noszą tag `headless-v2-<SHA>`. Wydania starszego formatu nie są nadpisywane. Ręczne buildy wymuszone, przypięte lub z edytorem oraz buildy z gałęzi eksperymentalnych publikują tylko artefakt, nie release.

## Ręczny test integracji (qa-infra-2)

Actions → VCMI headless QA → Run workflow → gałąź qa-infra-2.

- `audit_run_id`: ID udanego pełnego przebiegu publicznego Mods Audit posiadającego zadanie Engine pin.
- Alternatywnie `upstream_sha`: dokładny 40-znakowy SHA oficjalnego silnika. Nie podawaj obu opcji naraz.
- `build_editor`: wyłączone dla standardowego testera bitew.
- `force_build`: niepotrzebne na qa-infra-2 (build eksperymentalny i tak jest wymuszany).

Artefakty i logi CI są przechowywane przez 14 dni. Nie twórz PAT. Wydania z main są trwałe do ręcznego usunięcia.

## Aktualizacja prywatnej paczki

Zachowaj działające archiwum QA05C albo nowsze, w tym `data_user/txts.zip`. Pobierz ZIP aktualizacji z Releases lub artefaktu CI, rozpakowując zewnętrzne archiwum Actions, jeżeli jest to konieczne. Przykład na Windows z Pythonem 3.11+:

```powershell
py -3 scripts/merge_environment.py "C:\VCMI\VCMI_Headless_Private_QA05C.zip" "C:\VCMI\VCMI_Headless_Update_HASH.zip" "C:\VCMI\VCMI_Headless_Private_Updated_HASH.zip"
```

Skrypt weryfikuje manifesty i zachowuje prywatne dane. Nie nadpisuje starej paczki. Standardowy merge wymaga aktualizacji z binarnym testerem i bez opcjonalnego edytora. Nie publikuj połączonego archiwum, danych H3 ani logów zawierających prywatne informacje.

Po rozpakowaniu na Debianie 13 amd64:

```bash
bash scripts/restore_offline.sh
bash scripts/check_server.sh
bash scripts/check_battles.sh
```

Użyj nowego, pustego katalogu restored. Zachowaj poprzednią działającą paczkę na wypadek regresji.

## Zakres weryfikacji

- CI: kompilacja, linkowanie testera, wersja/pomoc i zależności offline; bez danych komercyjnych. Zielony CI nie oznacza zaliczenia bitew.
- QA05C: lokalnie potwierdzono inicjalizację danych gry, dziewięć autonomicznych bitew (w tym oblężenie i Stack Experience) oraz podstawową mapę RMG bez edytora. Testy konkretnych modów i deterministyczność nie są gwarantowane.
- Patche silnika są wyłącznie testowe. Niezgodność z upstream wymaga przeglądu.
- Nowe workflow z synchronizacją SHA i automatycznym linkowaniem testera wymaga jeszcze końcowego przebiegu integracyjnego. Do tego czasu main nie jest aktualizowane.
- APT pobiera aktualne wersje pakietów Debian 13; nie jest to bitowo odtwarzalna kompilacja. Limit kompilacji: 180 min.
