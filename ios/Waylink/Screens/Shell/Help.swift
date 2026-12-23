import Foundation

/// Help texts behind the small (i) buttons, copied from HELP in web-v0/js/views.js (via the Android app).
struct Help { let eyebrow, title: String; let paras: [String] }

let HELP: [String: Help] = [
    "readings": Help(eyebrow: "Today", title: "Readings", paras: ["Live from your bike over Bluetooth. Recorded rides keep them moving when it isn’t linked.", "Tap a trip to reset it."]),
    "reminders": Help(eyebrow: "Service", title: "Reminders", paras: ["Due at a distance or a date, whichever comes first. Green is fine, amber is soon, red is overdue."]),
    "mechanic": Help(eyebrow: "Service", title: "For the mechanic", paras: ["Notes for your next service. Tick them off when sorted."]),
    "visits": Help(eyebrow: "Service", title: "Workshop visits", paras: ["Every service with its date, odometer and bill. Handy at resale."]),
    "mileage": Help(eyebrow: "Fuel", title: "How mileage is worked out", paras: ["Fill to the brim, ride, then fill to the brim again. Mileage is km\u{00A0}÷\u{00A0}litres; top-ups count too."]),
    "brim": Help(eyebrow: "Fuel", title: "Filling to the brim", paras: ["Fill to the filler neck, not the first click. The same level each time keeps mileage accurate."]),
    "cost": Help(eyebrow: "Fuel", title: "Cost", paras: ["Your fuel spend and cost per km, from your fill-ups."]),
    "rehearse": Help(eyebrow: "Route", title: "Rehearse a route", paras: ["Plays a sample ride on your bike’s display, without moving."]),
    "testturn": Help(eyebrow: "Route", title: "Test one turn", paras: ["Sends one arrow to the bike to see how it looks.", "Under 100 m the arrow blinks."]),
    "display": Help(eyebrow: "Route", title: "Display", paras: ["What the bike shows while you navigate."]),
    "showbike": Help(eyebrow: "Alerts", title: "Show on the bike", paras: ["Choose what reaches your bike’s display.", "iPhone hides caller names, so the bike shows “Phone call”."]),
    "send": Help(eyebrow: "Alerts", title: "Test the display", paras: ["See how calls and chats look on the bike. Tests aren’t saved."]),
    "handlebar": Help(eyebrow: "Alerts", title: "Handlebar button", paras: ["The M button works only during a call.", "Tap to answer, hold 3 s to decline on the display. Pick up on the phone or headset."]),
    "riding": Help(eyebrow: "Settings", title: "Riding", paras: ["Auto-open ride mode, auto-record rides, and keep the screen on."]),
    "papers": Help(eyebrow: "Settings", title: "Records", paras: ["Service, fuel and papers, all on this phone."]),
    "backup": Help(eyebrow: "Settings", title: "Data & region", paras: ["Country sets currency, fuel price and emergency numbers.", "Back up before you change phones."]),
    "preview": Help(eyebrow: "Developer", title: "Preview states", paras: ["See the app empty or with extreme data. Your data returns when you exit."]),
    "developer": Help(eyebrow: "Settings", title: "Developer", paras: ["Try the app without a bike and see raw Bluetooth messages."]),
    "medical": Help(eyebrow: "Profile", title: "Medical ID", paras: ["Shown on SOS so helpers know your blood group, allergies and who to call."]),
]
