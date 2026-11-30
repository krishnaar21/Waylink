#!/usr/bin/env python3
"""Writes ios/Core/Sources/WaylinkCore/Model.swift: the saved-state structs, field for field the same as the
Android core's Model.kt (and the web app's JSON). Swift's synthesised Codable fails on a missing key, so each
struct gets a decoder that falls back to the same defaults as Kotlin. Edit the SPEC here, then run:
    python3 ios/tools/gen_model.py
"""
import os

SPEC = [
 ("AppState", "The whole saved state.", [
   ("v", "Int", "2"), ("onboarded", "Bool", "false"), ("sample", "Bool", "false"),
   ("profile", "Profile", "Profile()"), ("settings", "Settings", "Settings()"), ("alerts", "Alerts", "Alerts()"),
   ("vehicles", "[Vehicle]", "[]"), ("active", "String", '""'), ("glove", "[GloveDoc]", "[]"), ("places", "[Place]", "[]"),
 ]),
 ("Profile", "The rider.", [
   ("name", "String", '""'), ("phone", "String", '""'), ("email", "String", '""'), ("city", "String", '""'),
   ("country", "String", '"IN"'), ("licenceNo", "String", '""'), ("licenceExpiry", "Int?", "nil"), ("blood", "String", '""'),
   ("medical", "String", '""'), ("iceName", "String", '""'), ("icePhone", "String", '""'), ("photo", "String?", "nil"),
   ("avatar", "String", '"a1"'), ("since", "Int", "0"), ("fuelArea", "FuelArea?", "nil"), ("weatherAt", "WeatherAt?", "nil"),
 ]),
 ("GloveDoc", "A paper in the glovebox: slot is \"<vehicle id>:rc|insurance|puc|other\" or \"rider:licence\".", [
   ("slot", "String", None), ("name", "String", None), ("type", "String", None), ("added", "Int", None), ("expiry", "Int?", "nil"),
 ]),
 ("FuelArea", "", [("state", "String", None), ("place", "String", '""'), ("ts", "Int", "0")]),
 ("WeatherAt", "", [("lat", "Double", None), ("lon", "Double", None), ("place", "String", '""')]),
 ("Settings", "", [
   ("theme", "String", '"auto"'), ("accent", "String", '"wine"'), ("sounds", "Bool", "true"), ("autoRide", "Bool", "false"),
   ("autoRecord", "Bool", "false"), ("autoAsked", "Bool", "false"), ("wakeLock", "Bool", "true"), ("streetNames", "Bool", "false"),
   ("handlebarMedia", "Bool", "true"), ("reminders", "Bool", "true"), ("devUnlocked", "Bool", "false"), ("supporter", "Bool", "false"),
   ("adFree", "Bool", "false"), ("supporterPlus", "Bool", "false"), ("adRides", "Bool", "false"), ("adTop", "Bool", "false"),
   ("hideAds", "Bool", "false"), ("adLists", "Bool", "false"), ("tileLayout", "String", '"cards"'), ("simulated", "Bool", "false"),
   ("rideChart", "Int", "0"), ("progress", "String", '"gauge"'), ("font", "String", '"system"'), ("bodyFont", "String", '"system"'),
   ("iconStyle", "String", '"classic"'), ("icons", "String", '"line"'), ("devFrames", "Bool", "false"),
   ("alerts", "AlertSettings", "AlertSettings()"), ("navSource", "String", '"gmaps"'), ("speedAlert", "Int", "0"),
   ("autoReply", "Bool", "false"), ("autoReplyText", "String", "AUTO_REPLIES[0]"), ("autoReplyWhen", "String", '"riding"'),
   ("fuelNudge", "Bool", "true"), ("crashDetect", "Bool", "false"),
 ]),
 ("AlertSettings", "", [("calls", "Bool", "true"), ("waCalls", "Bool", "true"), ("waMsgs", "Bool", "true"), ("sms", "Bool", "true")]),
 ("Alerts", "", [("missed", "[NamedEvent]", "[]"), ("wa", "[NamedEvent]", "[]"), ("sent", "Int", "0"), ("log", "[LogEvent]", "[]")]),
 ("NamedEvent", "", [("name", "String", None), ("ts", "Int", None)]),
 ("LogEvent", "", [("kind", "String", None), ("name", "String", None), ("ts", "Int", None)]),
 ("Vehicle", "", [
   ("id", "String", "uid()"), ("model", "String", '"ns200"'), ("nickname", "String", '""'), ("plate", "String", '""'),
   ("colour", "String", "Catalog.COLOURS[0].hex"), ("photo", "String?", "nil"), ("photoSrc", "String?", "nil"), ("addedAt", "Int", "0"),
   ("odo", "Double", "0"), ("tripA", "TripMeter", "TripMeter()"), ("tripB", "TripMeter", "TripMeter()"), ("fuel", "[FuelEntry]", "[]"),
   ("fuelPrice", "Double?", "nil"), ("service", "[ServiceItem]", "[]"), ("records", "[ServiceRecord]", "[]"),
   ("checklist", "[ChecklistItem]", "[]"), ("trips", "[Trip]", "[]"), ("rideNo", "Int", "0"), ("parking", "Parking?", "nil"),
   ("display", "Bool", "true"), ("bike", "PairedBike", "PairedBike()"),
 ]),
 ("TripMeter", "", [("km", "Double", "0"), ("since", "Int", "0")]),
 ("FuelEntry", "", [("id", "String", "uid()"), ("ts", "Int", None), ("odo", "Double", None), ("litres", "Double", None), ("cost", "Double", None), ("full", "Bool", None)]),
 ("ServiceItem", "", [
   ("id", "String", "uid()"), ("kind", "String", None), ("name", "String", None), ("icon", "String", '"wrench"'),
   ("everyKm", "Double", "0"), ("everyDays", "Int", "0"), ("lastKm", "Double", "0"), ("lastDate", "Int", "0"),
   ("milestone", "Bool", "false"), ("targetKm", "Double?", "nil"), ("firstKm", "Double?", "nil"), ("firstDate", "Int?", "nil"),
 ]),
 ("ServiceRecord", "", [("id", "String", "uid()"), ("date", "Int", None), ("odo", "Double", None), ("title", "String", None), ("workshop", "String", '""'), ("cost", "Double", "0"), ("notes", "String", '""')]),
 ("ChecklistItem", "", [("id", "String", "uid()"), ("text", "String", None), ("done", "Bool", "false")]),
 ("Trip", "", [
   ("id", "String", "uid()"), ("n", "Int", None), ("start", "Int", None), ("end", "Int", None), ("km", "Double", None),
   ("sec", "Double", None), ("top", "Double", None), ("avg", "Double", None), ("title", "String", None), ("pts", "[[Double]]", "[]"),
 ]),
 ("Parking", "", [("lat", "Double", None), ("lng", "Double", None), ("ts", "Int", None), ("address", "String?", "nil"), ("photo", "String?", "nil")]),
 ("PairedBike", "", [("id", "String?", "nil"), ("name", "String?", "nil")]),
 ("Place", "A place the rider goes often: home, work, or anything else.", [
   ("id", "String", "uid()"), ("name", "String", None), ("kind", "String", '"pin"'), ("label", "String", '""'),
   ("lat", "Double?", "nil"), ("lng", "Double?", "nil"), ("address", "String", '""'), ("added", "Int", "0"),
 ]),
]

def decode(name, typ, default):
    opt = typ.endswith("?")
    base = typ[:-1] if opt else typ
    fn = {"Int": "int", "Double": "dbl", "Bool": "bool", "String": "str"}.get(base)
    if fn:
        if opt:
            return f"self.{name} = c.{fn}Opt(.{name})"
        if default is None:
            return f"self.{name} = try c.{fn}Req(.{name})"
        return f"self.{name} = c.{fn}(.{name}) ?? {default}"
    if opt:
        return f"self.{name} = c.obj(.{name}, {base}.self)"
    if default is None:
        return f"self.{name} = try c.decode({base}.self, forKey: .{name})"
    if base.startswith("["):
        return f"self.{name} = c.list(.{name}, {base}.self) ?? {default}"
    return f"self.{name} = c.obj(.{name}, {base}.self) ?? {default}"

out = ["// Generated by ios/tools/gen_model.py from the Android core's Model.kt. Do not edit; change the generator.",
       "// Field names and shapes match the web app's saved state (format v2), so backups move between all three apps.",
       "// Distances are km (Double); times are epoch milliseconds (Int).", "", "import Foundation", ""]
for sname, doc, fields in SPEC:
    if doc:
        out.append(f"/// {doc}")
    out.append(f"public struct {sname}: Codable, Equatable, Hashable, Sendable {{")
    for n, t, d in fields:
        out.append(f"    public var {n}: {t}")
    params = []
    for n, t, d in fields:
        params.append(f"{n}: {t}" + (f" = {d}" if d is not None else ""))
    out.append("")
    out.append("    public init(" + ", ".join(params) + ") {")
    for n, t, d in fields:
        out.append(f"        self.{n} = {n}")
    out.append("    }")
    out.append("")
    out.append("    enum CodingKeys: String, CodingKey { case " + ", ".join(n for n, _, _ in fields) + " }")
    out.append("")
    out.append("    public init(from decoder: Decoder) throws {")
    out.append("        let c = try decoder.container(keyedBy: CodingKeys.self)")
    for n, t, d in fields:
        out.append("        " + decode(n, t, d))
    out.append("    }")
    out.append("")
    out.append("    public func encode(to encoder: Encoder) throws {")
    out.append("        var c = encoder.container(keyedBy: CodingKeys.self)")
    for n, t, d in fields:
        if t.endswith("?"):
            out.append(f"        try c.encodeIfPresent({n}, forKey: .{n})")
        else:
            out.append(f"        try c.encode({n}, forKey: .{n})")
    out.append("    }")
    out.append("}")
    out.append("")

path = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "Core/Sources/WaylinkCore/Model.swift")
open(path, "w").write("\n".join(out))
print("wrote", path)
