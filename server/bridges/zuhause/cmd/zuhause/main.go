// Zuhause: Matrix-Bridge (mautrix bridgev2) für Home Assistant und den Sprachagenten Hermes.
// Login im Chat mit @zuhausebot:family-price.de: "login", dann HA-Adresse und Token.
package main

import (
	"maunium.net/go/mautrix/bridgev2/matrix/mxmain"

	"zuhause/pkg/connector"
)

// Werden beim Bauen mit -X gesetzt.
var (
	Tag       = "unknown"
	Commit    = "unknown"
	BuildTime = "unknown"
)

var m = mxmain.BridgeMain{
	Name:        "zuhause",
	URL:         "https://family-price.de",
	Description: "Home Assistant und Hermes im Matrix-Messenger.",
	Version:     "0.1.0",
	Connector:   &connector.ZuhauseConnector{},
}

func main() {
	m.InitVersion(Tag, Commit, BuildTime)
	m.Run()
}
