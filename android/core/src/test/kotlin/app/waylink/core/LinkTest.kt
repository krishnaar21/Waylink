package app.waylink.core

import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** Linking a computer: the phone's side must match the web's (web/js/wlcrypto.js) byte for byte. */
class LinkTest {
    // Made by the web code (WebCrypto) for this test: the web's public key, the phone's private scalar, the QR secret,
    // what both sides must derive, and an op the web sealed.
    private val phoneD = "BwRz7qCfRi82Y4l9HbLQp_M-magccJX2P2p7hcAS8-4"
    private val webPub = "BCzf4gII-_bOg5htQOotZF9e-eBlkgtqshUZ1ALf4BwZegksoENsZLa7je1zLMdGJBfUgIfwhskOLvKoEsRiRYs"
    private val secret = "2cCNr5-tr-gom2uw2K7rug"
    private val key = "1k7jb4aqTCexTev26ZeKKk4kXn7OEWlnFeYR-GneAb4"
    private val token = "D0msuzvqeGXVhmkdCCstb7IrRhVFVHLQ-I4I4mOr5EI"
    private val linkId = "RxzRtpxfuNDoEnaQr55pH4HAiR7L4tLk"
    private val sealedOp = "xPNnsNay3VAZaDgsY94ASOiuwQK8vzx3OMshNzcrutYFlhBY32O8cSk4sf88vj36ukThl9YaFXgjAxPUsrPhznfM9Rgab4vztfO7lYxwF60SpUC79DTz8XkdY8btZ1PAgrPU6_v07G51AnX2Pul6JnkvoNlSP-QgrWVKStX6qhyVLMlyt4lhnglPf7jsvmxAZ0YKxwYCnWIQUE4qqwJlD39MpoQ3dUqLFVBF67XmyJTYEiei3rYqXcEQvzgHebkjVSR_DywmZrxaddnAhqeaQ_TSgFqg_eqdzq4TsDvdeU-zXsGkWKC8j2pRL1HTTWZt_-s5gXuJdsHtadkqvget6DX63gUtP4lXQFpVa9x-jd1yl1yQ-bes5eVVt6XPhDwa5k0hspm0UHN27dVts7pGDJQFmhcszGNqJm1KlUhp1w"

    @Test fun derivesTheSameLinkAsTheWeb() {
        val l = LinkCrypto.derive(LinkCrypto.privateFromD(phoneD), webPub, secret)
        assertEquals(key, LinkCrypto.b64url(l.key))
        assertEquals(token, l.token)
        assertEquals(linkId, l.linkId)
    }

    @Test fun opensWhatTheWebSealed() {
        val json = LinkCrypto.open(LinkCrypto.unb64url(key), linkId, "op", LinkCrypto.unb64url(sealedOp))
        assertTrue(json.contains("\"op\":\"batch\""))
        // Another kind, another link or a changed byte must all fail.
        assertFailsWith<Exception> { LinkCrypto.open(LinkCrypto.unb64url(key), linkId, "vault", LinkCrypto.unb64url(sealedOp)) }
        assertFailsWith<Exception> { LinkCrypto.open(LinkCrypto.unb64url(key), "x" + linkId.drop(1), "op", LinkCrypto.unb64url(sealedOp)) }
        val bad = LinkCrypto.unb64url(sealedOp).also { it[20] = (it[20].toInt() xor 1).toByte() }
        assertFailsWith<Exception> { LinkCrypto.open(LinkCrypto.unb64url(key), linkId, "op", bad) }
    }

    @Test fun sealsAndOpensBothWays() {
        val a = LinkCrypto.newKeyPair(); val b = LinkCrypto.newKeyPair()
        val s = LinkCrypto.b64url(ByteArray(16) { it.toByte() })
        val la = LinkCrypto.derive(a.private, LinkCrypto.publicRaw(b), s)
        val lb = LinkCrypto.derive(b.private, LinkCrypto.publicRaw(a), s)
        assertEquals(la.token, lb.token)
        assertEquals(87, LinkCrypto.publicRaw(a).length)
        assertEquals("{\"x\":1}", LinkCrypto.open(lb.key, lb.linkId, "vault", LinkCrypto.seal(la.key, la.linkId, "vault", "{\"x\":1}")))
    }

    @Test fun readsOnlyRealCodes() {
        val qr = "waylink://link?v=1&p=AAAAAAAAAAAAAAAAAAAAAA&s=BBBBBBBBBBBBBBBBBBBBBB&k=$webPub&r=${LinkCrypto.RELAY}"
        val q = assertNotNull(LinkCrypto.parseQr(qr))
        assertEquals(LinkCrypto.RELAY, q.relay)
        assertEquals("localhost:8787", LinkCrypto.parseQr(qr.replace(LinkCrypto.RELAY, "localhost%3A8787"), "localhost:8787")?.relay)
        // Any other server is refused, however close its name.
        for (bad in listOf("evil.example.com", "localhost%3A8787", "waylink-relay.evil.workers.dev", "${LinkCrypto.RELAY}.evil.com", "${LinkCrypto.RELAY}%3A444", "x@${LinkCrypto.RELAY}", "%zz"))
            assertNull(LinkCrypto.parseQr(qr.replace(LinkCrypto.RELAY, bad)), bad)
        assertNull(LinkCrypto.parseQr("https://example.com"))
        assertNull(LinkCrypto.parseQr(qr.replace("v=1", "v=2")))
        assertNull(LinkCrypto.parseQr(qr.replace("r=waylink", "r=evil/path?x=waylink")))
    }

    @Test fun appliesTheWebsChanges() {
        val s = Sample.seed(AppState())
        val v = s.vehicle
        val json = LinkCrypto.open(LinkCrypto.unb64url(key), linkId, "op", LinkCrypto.unb64url(sealedOp)).replace("\"v1\"", "\"${v.id}\"")
        val out = LinkSync.apply(s, json)
        assertEquals(v.fuel.size + 1, out.vehicle.fuel.size)
        assertEquals(12411.0, out.vehicle.odo)
        assertEquals(102.9, out.vehicle.fuelPrice)
        assertEquals("Daily", out.vehicle.nickname)
        // Delete, checklist, unknown op, unknown vehicle, bad colour.
        val id = out.vehicle.fuel.first().id
        assertEquals(v.fuel.size, LinkSync.apply(out, """{"op":"delete","vid":"${v.id}","coll":"fuel","itemId":"$id"}""").vehicle.fuel.size)
        assertEquals(out, LinkSync.apply(out, """{"op":"launch","vid":"${v.id}"}"""))
        assertEquals(out, LinkSync.apply(out, """{"op":"odo","vid":"nope","km":5}"""))
        assertEquals(out.vehicle.colour, LinkSync.apply(out, """{"op":"patch","vid":"${v.id}","patch":{"colour":"red; x"}}""").vehicle.colour)
        val c = LinkSync.apply(out, """{"op":"upsert","vid":"${v.id}","coll":"checklist","item":{"id":"c1","text":"Horn","done":false}}""")
        assertTrue(c.vehicle.checklist.any { it.id == "c1" && it.text == "Horn" })
    }

    @Test fun neverTalksToAnotherRelay() {
        val c = Computer(linkId, token, key, "evil.example.com", 1L)
        assertFailsWith<IllegalArgumentException> { LinkClient().push(c, "{}") }
        assertFailsWith<IllegalArgumentException> { LinkClient().pull(c) }
    }

    /** Pins every field a linked computer gets. If this fails because the model grew, decide if the new field is private. */
    @Test fun vaultSendsOnlyTheListedFields() {
        val s = Sample.seed(AppState()).let {
            it.copy(profile = it.profile.copy(photo = "/x/profile-1.jpg", licenceNo = "KA05", licenceExpiry = 7L, email = "a@b.c", phone = "98",
                fuelArea = FuelArea("Karnataka", "Secretpur", 5), weatherAt = WeatherAt(12.97, 77.6412, "Secretpur")),
                settings = it.settings.copy(autoReplyText = "At the clinic", waApp = "business"),
                vehicles = it.vehicles.map { v -> v.copy(photo = "/x/bike-1.jpg", photoSrc = "/x/bike-2.jpg", parking = Parking(1.0, 2.0, 3)) })
        }
        val text = LinkSync.vault(s, 0, "Pixel 8", 1L)
        for (x in listOf("Secretpur", "77.6412", "clinic", "business", "KA05", "bike-1", "bike-2", "profile-1", "a@b.c", "licenceExpiry")) assertTrue(!text.contains(x), x)
        val st = Vault.json.parseToJsonElement(text).jsonObject["state"]!!.jsonObject
        assertEquals(setOf("v", "onboarded", "sample", "active", "profile", "settings", "vehicles"), st.keys)
        assertEquals(setOf("name", "city", "country", "avatar", "since", "fuelArea"), st["profile"]!!.jsonObject.keys)
        assertEquals("{\"state\":\"Karnataka\"}", st["profile"]!!.jsonObject["fuelArea"].toString())
        assertEquals(setOf("theme", "accent", "sounds", "font", "bodyFont", "iconStyle", "icons", "progress", "rideChart"), st["settings"]!!.jsonObject.keys)
        val allowed = setOf("id", "model", "nickname", "plate", "colour", "addedAt", "odo", "tripA", "tripB", "fuel", "fuelPrice", "service", "records", "checklist", "trips", "rideNo", "display")
        assertTrue(allowed.containsAll(st["vehicles"]!!.jsonArray[0].jsonObject.keys))
    }

    /** A backup can come from anyone: its picture paths may only name Waylink's own pictures. */
    @Test fun backupCannotPointAtOtherFiles() {
        fun back(p: String) = Vault.import(Vault.export(Sample.seed(AppState()).let { s ->
            s.copy(profile = s.profile.copy(photo = p), vehicles = s.vehicles.map { it.copy(photo = p, photoSrc = p, parking = Parking(1.0, 2.0, 3, photo = p)) }) }))
        for (bad in listOf("/data/data/app.waylink/files/waylink-state.json", "/data/user/0/app.waylink/files/../shared_prefs/bike-1.jpg", "../glove/x", "bike-1.jpg/../../x", "bike-1.jpg/..", "sticker-1.png.exe", "")) {
            val s = back(bad)
            assertNull(s.profile.photo, bad); assertNull(s.vehicle.photo, bad); assertNull(s.vehicle.photoSrc, bad); assertNull(s.vehicle.parking?.photo, bad)
        }
        val ok = "/data/user/0/app.waylink/files/sticker-1700000000000.webp"
        assertEquals(ok, back(ok).vehicle.photo)
        assertEquals("bike-1.jpg", back("bike-1.jpg").profile.photo)
    }

    @Test fun vaultLeavesPrivateThingsOnThePhone() {
        val s = Sample.seed(AppState()).let { it.copy(profile = it.profile.copy(blood = "B+", icePhone = "+91 98450 00000", medical = "Penicillin")) }
        val text = LinkSync.vault(s, 3, "Pixel 8", 1L)
        for (x in listOf("B+", "98450", "Penicillin", "\"parking\"", "\"glove\"", "\"places\"")) assertTrue(!text.contains(x), x)
        // The call-alert log stays on the phone (settings.alerts, the on/off switches, is fine to show).
        val st = Vault.json.parseToJsonElement(text).jsonObject["state"]!!.jsonObject
        assertTrue("alerts" !in st && "bike" !in st["vehicles"]!!.jsonArray[0].jsonObject)
        assertTrue(text.contains("\"ackSeq\":3") && text.contains("\"waylink-sync\""))
    }
}
