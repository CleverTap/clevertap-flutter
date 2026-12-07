package com.clevertap.clevertap_plugin

import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec
import android.os.Looper
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import java.nio.ByteBuffer

/**
 * Buffering lets the plugin hold native events until the Dart listener is ready.
 *
 * A real MethodChannel backed by a fake BinaryMessenger is registered as the
 * "native to Dart" channel. Every event that reaches Dart is decoded from the
 * bytes actually sent, so these tests assert exactly what Dart would receive.
 *
 * The emitter works on its own worker thread and hands the event to the main thread, so
 * every assertion first calls [settle]. Dart receives each event inside an envelope
 * (`__ctEnvelope`, `accountId`, `isDefault`, `payload`); [args] returns the payloads.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class CleverTapEventEmitterBufferingTest {

    private class RecordingMessenger : BinaryMessenger {
        val sent = mutableListOf<MethodCall>()
        var failOnSend = false

        override fun send(channel: String, message: ByteBuffer?) = send(channel, message, null)

        override fun send(channel: String, message: ByteBuffer?, callback: BinaryMessenger.BinaryReply?) {
            if (failOnSend) throw RuntimeException("boom")
            message!!.rewind()
            sent.add(StandardMethodCodec.INSTANCE.decodeMethodCall(message))
        }

        override fun setMessageHandler(channel: String, handler: BinaryMessenger.BinaryMessageHandler?) {}
    }

    // bufferable / non-bufferable examples from CleverTapEvent
    private val bufferable = CleverTapEvent.CLEVERTAP_IN_APP_NOTIFICATION_SHOWED // "inAppNotificationShow"
    private val bufferableName = "inAppNotificationShow"
    private val immediate = CleverTapEvent.CLEVERTAP_PROFILE_SYNC // "profileDataUpdated"
    private val immediateName = "profileDataUpdated"

    private lateinit var messenger: RecordingMessenger

    // The emitter is a singleton shared by every test class: what a test replaces is put
    // back in tearDown, so no other test sees these fakes.
    private lateinit var savedSender: (CleverTapEvent, Any?) -> Unit
    private lateinit var savedDefaultAccountId: () -> String?

    /** Waits for the emitter's worker, then runs what it posted to the main thread. */
    private fun settle() {
        CleverTapEventEmitter.awaitIdle()
        shadowOf(Looper.getMainLooper()).idle()
    }

    private fun sent(): List<MethodCall> {
        settle()
        return messenger.sent.toList()
    }

    private fun payloadOf(arguments: Any?): Any? = (arguments as Map<*, *>)["payload"]

    private fun names() = sent().map { it.method }
    private fun args() = sent().map { payloadOf(it.arguments) }

    @Before
    fun setUp() {
        // The tests rely on these two events behaving differently.
        assertTrue("$bufferable must be bufferable", bufferable.bufferable)
        assertFalse("$immediate must not be bufferable", immediate.bufferable)

        savedSender = CleverTapEventEmitter.sender
        savedDefaultAccountId = CleverTapEventEmitter.defaultAccountId
        CleverTapEventEmitter.defaultAccountId = { null }

        messenger = RecordingMessenger()
        CleverTapPlugin.nativeToDartMethodChannelSet.clear()
        CleverTapPlugin.nativeToDartMethodChannelSet.add(
            MethodChannel(messenger, "clevertap_plugin/native_to_dart")
        )
        CleverTapEventEmitter.resetAllBuffers(enableBuffers = true)
        settle()
    }

    @After
    fun tearDown() {
        settle()
        CleverTapPlugin.nativeToDartMethodChannelSet.clear()
        CleverTapEventEmitter.resetAllBuffers(enableBuffers = true)
        settle()
        CleverTapEventEmitter.sender = savedSender
        CleverTapEventEmitter.defaultAccountId = savedDefaultAccountId
    }

    @Test
    fun `bufferable event is held while buffering is enabled`() {
        CleverTapEventEmitter.emit(bufferable, mapOf("a" to 1))

        assertTrue("nothing should reach Dart yet", sent().isEmpty())
    }

    @Test
    fun `flush delivers buffered events in order with the mapped name`() {
        CleverTapEventEmitter.emit(bufferable, "first")
        CleverTapEventEmitter.emit(bufferable, "second")

        CleverTapEventEmitter.flushBuffer(bufferable)

        assertEquals(listOf(bufferableName, bufferableName), names())
        assertEquals(listOf<Any?>("first", "second"), args())
    }

    @Test
    fun `flush empties the buffer so a second flush sends nothing`() {
        CleverTapEventEmitter.emit(bufferable, "once")
        CleverTapEventEmitter.flushBuffer(bufferable)
        CleverTapEventEmitter.flushBuffer(bufferable)

        assertEquals(listOf<Any?>("once"), args())
    }

    // startEmission is what production calls when Dart sets its handler.
    @Test
    fun `startEmission sends the held events in the order they were emitted`() {
        CleverTapEventEmitter.emit(bufferable, "a")
        CleverTapEventEmitter.emit(bufferable, "b")
        assertTrue("nothing should reach Dart yet", sent().isEmpty())

        CleverTapEventEmitter.startEmission(bufferable)

        assertEquals(listOf(bufferableName, bufferableName), names())
        assertEquals(listOf<Any?>("a", "b"), args())
    }

    @Test
    fun `startEmission for an account sends only that account's held events, in order`() {
        CleverTapEventEmitter.emit(bufferable, "B", "b1")
        CleverTapEventEmitter.emit(bufferable, "C", "c1")
        CleverTapEventEmitter.emit(bufferable, "B", "b2")

        CleverTapEventEmitter.startEmission(bufferable, "B")

        assertEquals(listOf<Any?>("b1", "b2"), args())

        // account B is live now; account C is still held
        CleverTapEventEmitter.emit(bufferable, "B", "b3")
        CleverTapEventEmitter.emit(bufferable, "C", "c2")
        assertEquals(listOf<Any?>("b1", "b2", "b3"), args())
    }

    @Test
    fun `flushing an empty buffer sends nothing`() {
        CleverTapEventEmitter.flushBuffer(bufferable)

        assertTrue(sent().isEmpty())
    }

    @Test
    fun `non bufferable event is sent immediately`() {
        CleverTapEventEmitter.emit(immediate, "now")

        assertEquals(listOf(immediateName), names())
        assertEquals(listOf<Any?>("now"), args())
    }

    @Test
    fun `map params arrive in Dart intact`() {
        CleverTapEventEmitter.emit(immediate, mapOf("k" to "v", "n" to 3))

        assertEquals(mapOf("k" to "v", "n" to 3), payloadOf(sent().single().arguments))
    }

    @Test
    fun `every event reaches Dart inside an envelope`() {
        CleverTapEventEmitter.emit(immediate, "now")

        val envelope = sent().single().arguments as Map<*, *>
        assertEquals(true, envelope[CleverTapEventEmitter.ENVELOPE_MARKER])
        assertEquals(null, envelope["accountId"])
        assertEquals("now", envelope["payload"])
    }

    // isDefault tells Dart whether the event belongs to the default account. It is true for
    // the default account's ID and for no account ID, and false for any other account.
    @Test
    fun `envelope marks only the default account as default`() {
        CleverTapEventEmitter.defaultAccountId = { "DEF" }

        CleverTapEventEmitter.emit(immediate, "DEF", "d")
        CleverTapEventEmitter.emit(immediate, "OTHER", "o")
        CleverTapEventEmitter.emit(immediate, null, "n")

        val envelopes = sent().map { it.arguments as Map<*, *> }
        assertEquals(listOf("DEF", "OTHER", null), envelopes.map { it["accountId"] })
        assertEquals(listOf(true, false, true), envelopes.map { it["isDefault"] })
    }

    @Test
    fun `disabling a buffer makes later events go out immediately`() {
        CleverTapEventEmitter.disableBuffer(bufferable)

        CleverTapEventEmitter.emit(bufferable, "live")

        assertEquals(listOf<Any?>("live"), args())
    }

    @Test
    fun `events buffered before disable are still delivered on flush`() {
        CleverTapEventEmitter.emit(bufferable, "early")
        CleverTapEventEmitter.disableBuffer(bufferable)
        CleverTapEventEmitter.emit(bufferable, "late")

        // "late" went out directly, "early" is still waiting
        assertEquals(listOf<Any?>("late"), args())

        CleverTapEventEmitter.flushBuffer(bufferable)
        assertEquals(listOf<Any?>("late", "early"), args())
    }

    @Test
    fun `re-enabling a buffer buffers again`() {
        CleverTapEventEmitter.disableBuffer(bufferable)
        CleverTapEventEmitter.enableBuffer(bufferable)

        CleverTapEventEmitter.emit(bufferable, "held")

        assertTrue(sent().isEmpty())
    }

    @Test
    fun `resetAllBuffers drops queued events`() {
        CleverTapEventEmitter.emit(bufferable, "stale")

        CleverTapEventEmitter.resetAllBuffers(enableBuffers = true)
        CleverTapEventEmitter.flushBuffer(bufferable)

        assertTrue(sent().isEmpty())
    }

    @Test
    fun `resetAllBuffers with false makes bufferable events send immediately`() {
        CleverTapEventEmitter.resetAllBuffers(enableBuffers = false)

        CleverTapEventEmitter.emit(bufferable, "direct")

        assertEquals(listOf<Any?>("direct"), args())
    }

    @Test
    fun `buffers are independent per event`() {
        val other = CleverTapEvent.CLEVERTAP_PUSH_NOTIFICATION_CLICKED // "pushClickedPayloadReceived"
        CleverTapEventEmitter.emit(bufferable, "a")
        CleverTapEventEmitter.emit(other, "b")

        CleverTapEventEmitter.flushBuffer(other)

        assertEquals(listOf("pushClickedPayloadReceived"), names())
        assertEquals(listOf<Any?>("b"), args())
    }

    @Test
    fun `disableAllAndFlush delivers everything and stops buffering`() {
        CleverTapEventEmitter.emit(bufferable, "x")

        CleverTapEventEmitter.disableAllAndFlush()
        assertEquals(listOf<Any?>("x"), args())

        CleverTapEventEmitter.emit(bufferable, "y")
        assertEquals(listOf<Any?>("x", "y"), args())
    }

    // If one of these flags is turned off by mistake, that event is sent before the Dart
    // listener exists and is lost on a cold start.
    @Test
    fun `exactly these events are bufferable`() {
        val expected = setOf(
            CleverTapEvent.CLEVERTAP_PROFILE_DID_INITIALIZE,
            CleverTapEvent.CLEVERTAP_IN_APP_NOTIFICATION_DISMISSED,
            CleverTapEvent.CLEVERTAP_IN_APP_NOTIFICATION_BEFORE_SHOW,
            CleverTapEvent.CLEVERTAP_IN_APP_NOTIFICATION_SHOWED,
            CleverTapEvent.CLEVERTAP_INBOX_DID_INITIALIZE,
            CleverTapEvent.CLEVERTAP_ON_INAPP_BUTTON_CLICK,
            CleverTapEvent.CLEVERTAP_ON_DISPLAY_UNITS_LOADED,
            CleverTapEvent.CLEVERTAP_FEATURE_FLAGS_DID_UPDATE,
            CleverTapEvent.CLEVERTAP_PRODUCT_CONFIG_DID_INITIALIZE,
            CleverTapEvent.CLEVERTAP_PUSH_NOTIFICATION_CLICKED,
            CleverTapEvent.CLEVERTAP_ON_PUSH_AMP_PAYLOAD_RECEIVED,
            CleverTapEvent.CLEVERTAP_CUSTOM_TEMPLATE_PRESENT,
            CleverTapEvent.CLEVERTAP_CUSTOM_FUNCTION_PRESENT,
        )

        assertEquals(expected, CleverTapEvent.values().filter { it.bufferable }.toSet())
    }

    @Test
    fun `every bufferable event is held until it is flushed`() {
        val events = CleverTapEvent.values().filter { it.bufferable }

        events.forEach { CleverTapEventEmitter.emit(it, "held") }
        assertTrue("nothing should be sent while buffering", sent().isEmpty())

        events.forEach { CleverTapEventEmitter.flushBuffer(it) }
        assertEquals(events.size, sent().size)
    }

    @Test
    fun `enableAll turns buffering back on for every bufferable event`() {
        val events = CleverTapEvent.values().filter { it.bufferable }
        CleverTapEventEmitter.disableAllAndFlush()
        // Buffering is off, so an event goes out straight away.
        CleverTapEventEmitter.emit(bufferable, "live")
        assertEquals(listOf<Any?>("live"), args())

        CleverTapEventEmitter.enableAll()
        events.forEach { CleverTapEventEmitter.emit(it, "held") }

        // Only "live" was sent; every "held" event is waiting in its buffer.
        assertEquals(listOf<Any?>("live"), args())

        events.forEach { CleverTapEventEmitter.flushBuffer(it) }
        assertEquals(1 + events.size, sent().size)
    }

    @Test
    fun `unknown event is never sent`() {
        CleverTapEventEmitter.emit(CleverTapEvent.CLEVERTAP_UNKNOWN, "ignored")

        assertTrue(sent().isEmpty())
    }

    @Test
    fun `null params are passed through`() {
        CleverTapEventEmitter.emit(immediate, null)

        assertEquals(listOf(immediateName), names())
        assertEquals(listOf<Any?>(null), args())
    }

    // The exception is caught inside CleverTapPlugin.runOnMainThread, which sits
    // between the emitter and the channel. This test covers the whole path: a
    // channel failure must not crash, and later events must still go out.
    @Test
    fun `a failing channel does not crash and later events still go out`() {
        messenger.failOnSend = true
        CleverTapEventEmitter.emit(immediate, "lost") // must not throw
        // Let the failing send happen now, while the channel is still broken.
        settle()

        messenger.failOnSend = false
        CleverTapEventEmitter.emit(immediate, "delivered")

        assertEquals(listOf<Any?>("delivered"), args())
    }
}
