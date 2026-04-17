# HVCalcRatio

`HVCalcRatio.ps1` berechnet die Prozessor-Ueberbuchung fuer einen einzelnen Hyper-V-Host oder fuer alle Nodes eines Hyper-V-Clusters.

Das Script basiert auf der Logik aus `checkvCPURatios.ps1` und erweitert sie um:

- Unterstuetzung fuer Hyper-V-Hosts und Hyper-V-Cluster
- Ausgabe der Werte direkt in der Konsole
- Erzeugung einer ausfuehrlichen JSON-Datei
- Zusammenfassung ueber alle Hosts eines Clusters
- Robuste Parameter fuer Zielname und Ausgabepfad

## Voraussetzungen

- Windows PowerShell 5.1 oder PowerShell 7
- Hyper-V PowerShell Modul
- Bei Cluster-Abfragen: FailoverClusters PowerShell Modul
- Berechtigungen fuer `Get-VM`, `Get-CimInstance`, `Get-Cluster` und `Get-ClusterNode`
- Netzwerkzugriff auf den angegebenen Hyper-V-Host oder Cluster

## Parameter

### `-TargetName`

Pflichtparameter. Erwartet entweder:

- den Namen eines Hyper-V-Hosts
- den Namen eines Hyper-V-Clusters

### `-OutputPath`

Optional. Pfad fuer die JSON-Ausgabe.

Wenn kein Wert uebergeben wird, erzeugt das Script automatisch eine Datei im aktuellen Verzeichnis, zum Beispiel:

```powershell
HVCalcRatio_20260417_101530.json
```

## Verwendung

Einzelnen Host auswerten:

```powershell
.\HVCalcRatio.ps1 -TargetName "HVHOST01"
```

Cluster auswerten und JSON-Datei gezielt speichern:

```powershell
.\HVCalcRatio.ps1 -TargetName "HVCLUSTER01" -OutputPath "C:\Temp\HVCalcRatio_HVCLUSTER01.json"
```

## Konsolenausgabe

Das Script zeigt pro Host unter anderem folgende Werte an:

- physische Cores
- logische Cores
- virtuelle Cores
- Anzahl der VMs
- Ratio physische Cores zu vCores
- Ratio logische Cores zu vCores
- freier und gesamter Arbeitsspeicher

Danach folgt eine Gesamtauswertung ueber das Zielobjekt.

## JSON-Ausgabe

Die JSON-Datei enthaelt:

- Script-Metadaten
- Informationen ueber das Zielobjekt
- eine Gesamtauswertung
- Detaildaten je Hyper-V-Host
- Zeitstempel und ausfuehrenden Rechner

Beispielhafte Struktur:

```json
{
  "ScriptName": "HVCalcRatio",
  "ScriptVersion": "1.0.0",
  "Target": {
    "Name": "HVCLUSTER01",
    "Type": "Cluster",
    "ClusterName": "HVCLUSTER01",
    "Hosts": [
      "HVNODE01",
      "HVNODE02"
    ]
  },
  "Summary": {},
  "Hosts": []
}
```

## Berechnungslogik

Das Script verwendet folgende Datenquellen:

- `Get-VM` fuer die Summe der konfigurierten virtuellen Prozessoren aller VMs
- `Get-CimInstance Win32_Processor` fuer physische und logische Cores
- `Get-CimInstance Win32_OperatingSystem` fuer Speicherwerte
- `Get-Cluster` und `Get-ClusterNode` fuer die Aufloesung eines Clusters

Die wichtigsten Kennzahlen werden so berechnet:

- Ratio physisch = `VirtualCores / PhysicalCores`
- Ratio logisch = `VirtualCores / LogicalCores`

Die Ausgabe erfolgt zusaetzlich als Zeichenkette im Format `1:x`.

## Hinweise

- Die Werte beziehen sich auf die aktuell konfigurierten virtuellen Prozessoren aller VMs auf dem jeweiligen Host.
- Das Script prueft nicht automatisch, ob Live-Migrationen oder spezielle Lastszenarien die Interpretation beeinflussen.
- Der im Script ausgegebene konservative Richtwert fuer logische Cores lautet `1:8`.

## Dateien

- `HVCalcRatio.ps1` - Hauptscript
- `README.md` - Dokumentation
