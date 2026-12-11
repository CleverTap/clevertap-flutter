package com.clevertap.clevertap_plugin

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.math.BigDecimal

/**
 * Tests for the parts of [Utils] that build what Dart receives (JSON to map and list, with the
 * Flutter codec rules) and what the push primer and the App Inbox style are built from.
 *
 * The SDK model classes (EventDetail, UserEventLog and similar) are not built here: their
 * constructors differ between SDK versions. Only their null handling is tested.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class UtilsConversionTest {

    private enum class Action { CLOSE }

    // ---- jsonToMap: values the Flutter codec can send ------------------------

    @Test
    fun `jsonToMap keeps the number and boolean types the codec accepts`() {
        val json = JSONObject()
            .put("int", 1)
            .put("long", 5_000_000_000L)
            .put("double", 9.99)
            .put("flag", true)
            .put("text", "Sale")

        val map = Utils.jsonToMap(json)

        assertEquals(1, map["int"])
        assertEquals(5_000_000_000L, map["long"])
        assertEquals(9.99, map["double"])
        assertEquals(true, map["flag"])
        assertEquals("Sale", map["text"])
    }

    @Test
    fun `jsonToMap sends a number type the codec rejects as text`() {
        // BigDecimal makes the Flutter codec throw "Unsupported Number type".
        val json = JSONObject().put("price", BigDecimal("12.50"))

        assertEquals("12.50", Utils.jsonToMap(json)["price"])
    }

    @Test
    fun `jsonToMap sends an object the codec cannot encode as its text`() {
        // The SDK can put an enum into the push primer JSON. The codec cannot encode it.
        val json = JSONObject().put("action", Action.CLOSE)

        assertEquals("CLOSE", Utils.jsonToMap(json)["action"])
    }

    @Test
    fun `jsonToMap keeps JSON null as null for the codec`() {
        val map = Utils.jsonToMap(JSONObject().put("gone", JSONObject.NULL))

        assertTrue("key must stay in the map", map.containsKey("gone"))
        // JSONObject.NULL.equals(null) is true, and the codec writes null for it.
        assertTrue(JSONObject.NULL == map["gone"])
    }

    // ---- jsonToMap: nesting ---------------------------------------------------

    @Test
    fun `jsonToMap converts objects inside arrays and arrays inside arrays`() {
        val json = JSONObject().put(
            "rows",
            JSONArray()
                .put(JSONObject().put("id", 1))
                .put(JSONArray().put("a").put(2).put(BigDecimal("1.5")))
        )

        val rows = Utils.jsonToMap(json)["rows"] as List<*>

        assertEquals(mapOf("id" to 1), rows[0])
        assertEquals(listOf("a", 2, "1.5"), rows[1])
    }

    @Test
    fun `jsonToMap applies the codec rules at every depth`() {
        val json = JSONObject().put(
            "outer",
            JSONObject().put("inner", JSONObject().put("price", BigDecimal("0.10")))
        )

        val outer = Utils.jsonToMap(json)["outer"] as Map<*, *>
        val inner = outer["inner"] as Map<*, *>

        assertEquals("0.10", inner["price"])
    }

    // ---- null input to the model converters ----------------------------------

    @Test
    fun `eventDetailToMap returns an empty map for null`() {
        // SDK 9.0.0 can return null from getDetails, and the plugin passes it on.
        assertTrue(Utils.eventDetailToMap(null).isEmpty())
    }

    @Test
    fun `eventLogToMap returns an empty map for null`() {
        assertTrue(Utils.eventLogToMap(null).isEmpty())
    }

    @Test
    fun `historyEventLogToMap returns an empty map for null`() {
        assertTrue(Utils.historyEventLogToMap(null).isEmpty())
    }

    @Test
    fun `historyEventDetailToMap returns an empty map for null`() {
        assertTrue(Utils.historyEventDetailToMap(null).isEmpty())
    }

    @Test
    fun `displayUnitListToArrayList returns an empty list for null`() {
        assertTrue(Utils.displayUnitListToArrayList(null).isEmpty())
    }

    @Test
    fun `inboxMessageListToArrayList returns an empty list for null`() {
        assertTrue(Utils.inboxMessageListToArrayList(null).isEmpty())
    }

    // ---- localInAppFromMap (push primer) --------------------------------------

    private fun primer(vararg extra: Pair<String, Any?>): Map<String, Any> {
        val map = mutableMapOf<String, Any?>(
            "inAppType" to "half-interstitial",
            "titleText" to "Get notified",
            "messageText" to "Allow push to get offers",
            "followDeviceOrientation" to false,
            "positiveBtnText" to "Allow",
            "negativeBtnText" to "Later",
        )
        map.putAll(extra)
        @Suppress("UNCHECKED_CAST")
        return map.filterValues { it != null } as Map<String, Any>
    }

    @Test
    fun `localInAppFromMap returns null for a null map`() {
        assertNull(Utils.localInAppFromMap(null))
    }

    @Test
    fun `localInAppFromMap builds the config from the required fields`() {
        val config = Utils.localInAppFromMap(primer())

        assertNotNull(config)
        val text = config.toString()
        assertTrue(text, text.contains("Get notified"))
        assertTrue(text, text.contains("Allow push to get offers"))
        assertTrue(text, text.contains("Allow"))
        assertTrue(text, text.contains("Later"))
    }

    @Test
    fun `localInAppFromMap accepts the alert type`() {
        assertNotNull(Utils.localInAppFromMap(primer("inAppType" to "alert")))
    }

    @Test
    fun `localInAppFromMap adds the optional fields when they are given`() {
        val config = Utils.localInAppFromMap(
            primer(
                "backgroundColor" to "#FFFFFF",
                "btnBorderColor" to "#000001",
                "imageUrl" to "https://example.com/primer.png",
                "altText" to "primer picture",
                "fallbackToSettings" to true,
            )
        )

        // The JSON keys below are the SDK's own. The text form escapes the slashes of a URL,
        // so the values are read from the JSON, not searched in its text.
        assertEquals("#FFFFFF", config!!.getString("bg"))
        val media = config.getJSONObject("media")
        assertEquals("https://example.com/primer.png", media.getString("url"))
        assertEquals("primer picture", media.getString("alt_text"))
        assertTrue(config.toString().contains("#000001"))
        assertEquals(true, config.getBoolean("fallbackToNotificationSettings"))
    }

    @Test
    fun `localInAppFromMap returns null when a value has the wrong type`() {
        // titleText must be a String. A wrong type must not crash the app.
        assertNull(Utils.localInAppFromMap(primer("titleText" to 123)))
    }

    @Test
    fun `localInAppFromMap throws when a required field is missing`() {
        val withoutTitle = primer().filterKeys { it != "titleText" }
        try {
            Utils.localInAppFromMap(withoutTitle)
            fail("expected IllegalArgumentException")
        } catch (e: IllegalArgumentException) {
            assertTrue(e.message, e.message!!.contains("Mandatory"))
        }
    }

    @Test
    fun `localInAppFromMap throws when the in-app type is not known`() {
        try {
            Utils.localInAppFromMap(primer("inAppType" to "full-screen"))
            fail("expected IllegalArgumentException")
        } catch (e: IllegalArgumentException) {
            // an unknown type is read as missing, which is a required field
        }
    }

    // ---- jsonToStyleConfig (App Inbox style) ---------------------------------

    @Test
    fun `jsonToStyleConfig copies the text and color fields`() {
        val style = Utils.jsonToStyleConfig(
            JSONObject()
                .put("navBarTitle", "My Inbox")
                .put("navBarTitleColor", "#FFFFFF")
                .put("navBarColor", "#111111")
                .put("inboxBackgroundColor", "#EEEEEE")
        )

        assertEquals("My Inbox", style.navBarTitle)
        assertEquals("#FFFFFF", style.navBarTitleColor)
        assertEquals("#111111", style.navBarColor)
        assertEquals("#EEEEEE", style.inboxBackgroundColor)
    }

    @Test
    fun `jsonToStyleConfig ignores keys it does not know`() {
        val style = Utils.jsonToStyleConfig(JSONObject().put("somethingNew", "x"))

        assertNotNull(style)
    }
}
