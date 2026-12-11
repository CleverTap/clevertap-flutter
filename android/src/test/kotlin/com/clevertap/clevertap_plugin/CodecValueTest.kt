package com.clevertap.clevertap_plugin

import io.flutter.plugin.common.StandardMessageCodec
import java.math.BigDecimal
import java.math.BigInteger
import org.junit.Assert.assertEquals
import org.junit.Assert.assertSame
import org.junit.Assert.assertThrows
import org.junit.Test

/**
 * Utils.toCodecValue: every plain JSON value the plugin sends to Dart must be one the Flutter codec
 * can encode. The push primer's JSON holds the SDK enum InAppActionType.CLOSE (CTLocalInApp.kt,
 * SDK 8.6.0); unconverted, the codec threw and the app crashed. Since SDK 9.0.0 that enum is
 * SDK-internal, so this test uses a stand-in enum shaped the same way (toString is the payload id).
 */
class CodecValueTest {

    private enum class InAppActionType(private val stringValue: String) {
        CLOSE("close");

        override fun toString(): String = stringValue
    }

    private val codec = StandardMessageCodec.INSTANCE

    @Test
    fun theSdkEnum_rawFailsInTheCodec_convertedIsItsText() {
        // Control: the value the primer carried, unconverted.
        assertThrows(IllegalArgumentException::class.java) {
            codec.encodeMessage(mapOf("type" to InAppActionType.CLOSE))
        }
        val converted = Utils.toCodecValue(InAppActionType.CLOSE)
        assertEquals("close", converted)
        codec.encodeMessage(mapOf("type" to converted)) // no exception
    }

    @Test
    fun valuesTheCodecKnows_areKeptAsTheyAre() {
        for (value in listOf("text", true, 7, 7L, 1.5, 1.5f, 7.toShort(), 7.toByte(), BigInteger.TEN)) {
            assertSame(value, Utils.toCodecValue(value))
        }
        assertEquals(null, Utils.toCodecValue(null))
    }

    // The codec accepts only some Number types; others must become text too.
    @Test
    fun aNumberTypeTheCodecRejects_becomesItsText() {
        assertThrows(IllegalArgumentException::class.java) {
            codec.encodeMessage(BigDecimal("1.25"))
        }
        assertEquals("1.25", Utils.toCodecValue(BigDecimal("1.25")))
    }
}
