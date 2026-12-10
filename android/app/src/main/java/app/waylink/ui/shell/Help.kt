package app.waylink.ui.shell

/** Help texts behind the small (i) buttons, copied from HELP in web-v0/js/views.js. */
data class Help(val eyebrow: String, val title: String, val paras: List<String>)

val HELP: Map<String, Help> = mapOf(
    "readings" to Help("Today", "Readings", listOf("From your bike over Bluetooth. Recorded rides keep them moving when it isn’t linked.", "Tap a trip to reset it. Range gets better after a few full tanks.")),
    "reminders" to Help("Service", "Reminders", listOf("Due after a distance or a time, whichever comes first.", "Green is fine, amber is due soon, red is overdue. Tap a job to mark it done.")),
    "mechanic" to Help("Service", "For the mechanic", listOf("Notes for your next service. Tick each off once sorted.")),
    "visits" to Help("Service", "Workshop visits", listOf("What was done, where, and the bill. Handy for resale or warranty.")),
    "mileage" to Help("Fuel", "How mileage is worked out", listOf("Fill to the brim, ride, then fill to the brim again. Distance ÷ litres added is your mileage.", "Log top-ups too. The next full tank does the maths.")),
    "brim" to Help("Fuel", "Filling to the brim", listOf("Fill up to the filler neck, not just to the first click. The same level each time keeps mileage exact.", "For top-ups, turn this off.")),
    "cost" to Help("Fuel", "Cost", listOf("Fuel spend and cost per km, from your fill-ups.")),
    "rehearse" to Help("Route", "Rehearse a route", listOf("Plays a sample ride on your bike’s display, without moving.")),
    "testturn" to Help("Route", "Test one turn", listOf("Sends one arrow to the bike to see how it shows.", "Under 100 m it blinks, like on the road.")),
    "display" to Help("Route", "Display", listOf("Choices for what the bike shows while you navigate.")),
    "showbike" to Help("Alerts", "Show on the bike", listOf("Choose which calls and chats reach your bike.", "Only names and counts are sent. Messages stay on this phone.")),
    "send" to Help("Alerts", "Test the display", listOf("See how calls and chats look on your display.", "Tests aren’t saved.")),
    "handlebar" to Help("Alerts", "Handlebar button", listOf("The M button on the left switch works during calls.", "Tap to answer. Hold 3 seconds to decline or end.")),
    "riding" to Help("Settings", "Riding", listOf("When ride mode opens, whether rides record themselves, and whether the screen stays on.")),
    "papers" to Help("Settings", "Records", listOf("Service, fuel and papers, kept on this phone.")),
    "backup" to Help("Settings", "Data & region", listOf("Your country sets currency, fuel price and emergency numbers. Back up before you change phones.")),
    "preview" to Help("Developer", "Preview states", listOf("See the app empty or with extreme data. Your data returns when you tap Exit.")),
    "developer" to Help("Settings", "Developer", listOf("Try the app without a bike, and see raw Bluetooth messages.")),
    "medical" to Help("Profile", "Medical ID", listOf("Shown on the SOS screen for whoever helps. Stays on this phone.")),
)
