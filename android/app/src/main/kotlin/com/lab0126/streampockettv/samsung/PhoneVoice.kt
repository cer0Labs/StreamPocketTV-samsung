package com.lab0126.streampockettv.samsung

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.speech.tts.TextToSpeech
import java.util.Locale

/** Lee un paso en voz alta con la voz del móvil. Tarda en arrancar: solo se enciende cuando hace falta. */
class PhoneVoice(private val context: Context) {
    private enum class State { IDLE, STARTING, READY }

    private val main = Handler(Looper.getMainLooper())
    private val waiting = mutableListOf<(Boolean) -> Unit>()
    private var engine: TextToSpeech? = null
    private var state = State.IDLE

    /** Si hay una voz para ese idioma («es-ES»). Sin ella no se enseña el botón de escuchar. */
    fun canSpeak(language: String, then: (Boolean) -> Unit) = whenReady { ready ->
        then(ready && has(Locale.forLanguageTag(language)))
    }

    /** Dice el texto, algo más despacio de lo normal. Corta lo que se estuviera diciendo. */
    fun speak(text: String, language: String, then: (Boolean) -> Unit) = whenReady { ready ->
        val locale = Locale.forLanguageTag(language)
        val tts = engine
        if (!ready || tts == null || !has(locale)) {
            then(false)
        } else {
            tts.setLanguage(locale)
            tts.setSpeechRate(0.9f)
            then(tts.speak(text, TextToSpeech.QUEUE_FLUSH, null, "step") == TextToSpeech.SUCCESS)
        }
    }

    fun stop() {
        engine?.stop()
    }

    fun shutdown() {
        engine?.shutdown()
        engine = null
        state = State.IDLE
        waiting.clear()
    }

    private fun has(locale: Locale): Boolean =
        (engine?.isLanguageAvailable(locale) ?: TextToSpeech.LANG_NOT_SUPPORTED) >= TextToSpeech.LANG_AVAILABLE

    private fun whenReady(then: (Boolean) -> Unit) {
        if (state == State.READY) return then(true)
        waiting += then
        if (state == State.STARTING) return
        state = State.STARTING
        // Si el móvil no tiene ninguna voz, contesta antes de que `engine` tenga valor: por eso se deja para después.
        engine = TextToSpeech(context) { status -> main.post { started(status == TextToSpeech.SUCCESS) } }
    }

    private fun started(ok: Boolean) {
        if (state != State.STARTING) return
        state = if (ok) State.READY else State.IDLE
        val pending = waiting.toList()
        waiting.clear()
        pending.forEach { it(ok) }
    }
}
