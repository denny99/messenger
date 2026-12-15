package connector

import (
	"fmt"
	"sort"
	"strconv"
	"strings"
)

// StatusConfig: feste Entitäten für PV-Leistung und Batterie-Ladestand. Leer = Heuristik (siehe unten).
type StatusConfig struct {
	PVPower    string `yaml:"pv_power"`
	BatterySoC string `yaml:"battery_soc"`
}

// maxNames: so viele Namen zeigt eine Zeile, der Rest wird nur gezählt.
const maxNames = 8

// FormatStatus baut die Antwort auf "status" aus GET /api/states. Bewusst einfache Regeln:
//   - Licht: Domain light, Zustand on. Lichtgruppen (Attribut entity_id) zählen nicht, sonst doppelt.
//   - Offen: Domain cover, Zustand open oder opening; current_position in Klammern, wenn vorhanden.
//   - Heizung: Domain climate mit Attribut current_temperature; Solltemperatur (temperature) dahinter.
//   - PV: status.pv_power, sonst der erste Sensor mit device_class power, dessen ID "pv" enthält
//     (IDs mit "pv_power" oder "pv_leistung" zuerst).
//   - Batterie: status.battery_soc, sonst der erste Sensor mit device_class battery in %, dessen ID
//     auf einen Hausspeicher deutet (state_of_charge, _soc, ladezustand, speicher, hausbatterie).
//     Handys, Sensoren und Autos haben auch device_class battery, deshalb nur über den Namen.
//
// Was nicht da oder unavailable ist, fehlt in der Antwort.
func FormatStatus(states []HAState, cfg StatusConfig) string {
	sorted := make([]HAState, len(states))
	copy(sorted, states)
	sort.Slice(sorted, func(i, j int) bool { return sorted[i].EntityID < sorted[j].EntityID })

	var lightsOn, coversOpen, climates []string
	byID := make(map[string]HAState, len(sorted))
	for _, s := range sorted {
		byID[s.EntityID] = s
		switch s.Domain() {
		case "light":
			if s.State == "on" && s.Attributes["entity_id"] == nil {
				lightsOn = append(lightsOn, s.Name())
			}
		case "cover":
			if s.State == "open" || s.State == "opening" {
				name := s.Name()
				if pos, ok := s.AttrFloat("current_position"); ok {
					name += fmt.Sprintf(" (%s %%)", formatNumber(pos, 0))
				}
				coversOpen = append(coversOpen, name)
			}
		case "climate":
			if isUnavailable(s.State) {
				continue
			}
			cur, ok := s.AttrFloat("current_temperature")
			if !ok {
				continue
			}
			line := fmt.Sprintf("%s %s °C", s.Name(), formatNumber(cur, 1))
			if target, ok := s.AttrFloat("temperature"); ok {
				line += fmt.Sprintf(" (Soll %s)", formatNumber(target, 1))
			}
			climates = append(climates, line)
		}
	}

	var b strings.Builder
	b.WriteString("🏠 Status\n")
	if len(lightsOn) == 0 {
		b.WriteString("💡 Kein Licht an\n")
	} else {
		fmt.Fprintf(&b, "💡 Licht an (%d): %s\n", len(lightsOn), joinNames(lightsOn))
	}
	if len(coversOpen) == 0 {
		b.WriteString("🪟 Nichts offen\n")
	} else {
		fmt.Fprintf(&b, "🪟 Offen (%d): %s\n", len(coversOpen), joinNames(coversOpen))
	}
	if len(climates) > 0 {
		fmt.Fprintf(&b, "🌡️ Heizung: %s\n", joinNames(climates))
	}
	if pv, ok := pickState(byID, sorted, cfg.PVPower, isPVPower); ok {
		if val, ok := parseState(pv); ok {
			fmt.Fprintf(&b, "☀️ PV: %s\n", formatPower(val, pv.AttrString("unit_of_measurement")))
		}
	}
	if bat, ok := pickState(byID, sorted, cfg.BatterySoC, isHomeBattery); ok {
		if val, ok := parseState(bat); ok {
			fmt.Fprintf(&b, "🔋 Batterie: %s %%\n", formatNumber(val, 0))
		}
	}
	return strings.TrimRight(b.String(), "\n")
}

// pickState nimmt die konfigurierte Entität, sonst den besten Treffer der Heuristik (Rang > 0, kleinster Rang zuerst).
func pickState(byID map[string]HAState, sorted []HAState, configured string, rank func(HAState) int) (HAState, bool) {
	if configured != "" {
		s, ok := byID[configured]
		return s, ok
	}
	best, bestRank := HAState{}, 0
	for _, s := range sorted {
		if isUnavailable(s.State) {
			continue
		}
		if r := rank(s); r > 0 && (bestRank == 0 || r < bestRank) {
			best, bestRank = s, r
		}
	}
	return best, bestRank > 0
}

func isPVPower(s HAState) int {
	if s.Domain() != "sensor" || s.AttrString("device_class") != "power" {
		return 0
	}
	id := strings.ToLower(s.EntityID)
	switch {
	case strings.Contains(id, "pv_power") || strings.Contains(id, "pv_leistung"):
		return 1
	case strings.Contains(id, "pv"):
		return 2
	}
	return 0
}

func isHomeBattery(s HAState) int {
	if s.Domain() != "sensor" || s.AttrString("device_class") != "battery" || s.AttrString("unit_of_measurement") != "%" {
		return 0
	}
	id := strings.ToLower(s.EntityID)
	for _, hint := range []string{"state_of_charge", "_soc", "ladezustand", "speicher", "hausbatterie"} {
		if strings.Contains(id, hint) {
			return 1
		}
	}
	return 0
}

func isUnavailable(state string) bool {
	return state == "unavailable" || state == "unknown" || state == ""
}

func parseState(s HAState) (float64, bool) {
	if isUnavailable(s.State) {
		return 0, false
	}
	f, err := strconv.ParseFloat(s.State, 64)
	return f, err == nil
}

// formatPower zeigt Watt ab 1000 als kW mit einer Nachkommastelle.
func formatPower(val float64, unit string) string {
	if unit == "kW" {
		val *= 1000
	}
	if val >= 1000 || val <= -1000 {
		return formatNumber(val/1000, 1) + " kW"
	}
	return formatNumber(val, 0) + " W"
}

// formatNumber schreibt deutsch mit Komma und lässt ",0" weg.
func formatNumber(val float64, decimals int) string {
	s := strconv.FormatFloat(val, 'f', decimals, 64)
	if decimals > 0 {
		s = strings.TrimSuffix(s, "."+strings.Repeat("0", decimals))
	}
	return strings.Replace(s, ".", ",", 1)
}

func joinNames(names []string) string {
	if len(names) <= maxNames {
		return strings.Join(names, ", ")
	}
	return strings.Join(names[:maxNames], ", ") + fmt.Sprintf(" und %d weitere", len(names)-maxNames)
}
