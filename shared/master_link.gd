class_name MasterLink
extends RefCounted
## #425 route 2: het protocol tussen het spel en de master server. Eén TCP-poort (standaard 7790), één
## verzoek per verbinding: de client stuurt een frame, de master antwoordt met één frame en sluit.
## Een frame is 4 bytes lengte (little-endian) gevolgd door een JSON-object in UTF-8.
##
## Los van het spelprotocol: `NET_VERSION` gaat over wat peers in een match uitwisselen; dit protocol
## draagt zijn eigen versie in `p` ("GVM1"). Een master die een andere `p` krijgt, weigert het verzoek.
##
## Verzoeken ({"p": PROTO, "op": ...}):
##   announce {port}  een server meldt zich aan (hartslag); de master controleert hem zelf via de
##                    info-query op port + 1 voordat hij in de lijst komt
##   list             de gecontroleerde servers: {"servers": [{"a": "ip:port", "n", "v", "b"}]}
##   submit, board, ghost  #426: de online ranglijsten van Trials (zie MasterBoard)
## Elk antwoord heeft "ok" (bool) en bij een fout "err".

const PROTO := "GVM1"
const DEFAULT_PORT := 7790
## De officiële master draait naast de officiële server (Game.DEFAULT_FAVORITES).
const DEFAULT_ADDRESS := "77.169.214.14:7790"
## Grootste frame dat beide kanten accepteren: ruim genoeg voor een lange ghost (#426), klein genoeg
## dat een kapotte lengte geen geheugen opeet.
const MAX_FRAME := 262144
## Zo lang mag een verzoek duren, van verbinden tot antwoord, aan beide kanten.
const TIMEOUT_MS := 5000


static func encode(data: Dictionary) -> PackedByteArray:
	var body := JSON.stringify(data).to_utf8_buffer()
	var out := PackedByteArray()
	out.resize(4)
	out.encode_u32(0, body.size())
	out.append_array(body)
	return out


## [verbruikt, Dictionary]. Verbruikt 0: wacht op meer bytes. -1: kapot frame (te groot, geen object).
static func decode(buf: PackedByteArray) -> Array:
	if buf.size() < 4:
		return [0, {}]
	var n := buf.decode_u32(0)
	if n > MAX_FRAME:
		return [-1, {}]
	if buf.size() < 4 + n:
		return [0, {}]
	var parsed: Variant = JSON.parse_string(buf.slice(4, 4 + n).get_string_from_utf8())
	if typeof(parsed) != TYPE_DICTIONARY:
		return [-1, {}]
	return [4 + n, parsed]


## "host:port" -> ["host", port], of [] als het geen bruikbaar adres is.
static func split_address(address: String) -> Array:
	var a := address.strip_edges()
	var cut := a.rfind(":")
	if cut <= 0:
		return []
	var port := int(a.substr(cut + 1))
	if port <= 0 or port > 65535:
		return []
	return [a.substr(0, cut), port]


## Een servernaam uit de lijst is data van een vreemde: kort, één regel, geen stuurtekens.
static func clean_label(raw: Variant, fallback := "Server") -> String:
	var s := str(raw).strip_edges()
	var out := ""
	for ch in s:
		if ch.unicode_at(0) >= 32 and ch.unicode_at(0) != 127:
			out += ch
	out = out.strip_edges().left(32)
	return out if out != "" else fallback
