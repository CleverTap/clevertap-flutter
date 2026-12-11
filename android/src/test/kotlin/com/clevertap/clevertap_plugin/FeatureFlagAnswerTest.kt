package com.clevertap.clevertap_plugin

import com.clevertap.clevertap_plugin.DartToNativePlatformCommunicator.Companion.featureFlagAnswer
import org.junit.Assert.assertEquals
import org.junit.Test

/** getFeatureFlag when the account has no feature flag controller. */
class FeatureFlagAnswerTest {

    @Test
    fun noController_answersWithTheDefaultTheCallerPassed() {
        assertEquals(true, featureFlagAnswer(null, true))
        assertEquals(false, featureFlagAnswer(null, false))
    }

    @Test
    fun withController_theControllersAnswerWins() {
        assertEquals(false, featureFlagAnswer(false, true))
        assertEquals(true, featureFlagAnswer(true, false))
    }
}
