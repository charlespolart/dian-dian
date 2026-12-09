package app.mydiandian.widgets

import android.content.Context
import android.graphics.Typeface

/**
 * The app's fonts, from the Flutter assets inside the APK: Silkscreen for
 * names and headers, DotGothic16 for the rest. Glyphs they lack (Chinese)
 * come from the system's fonts, as in the app.
 */
object Fonts {
    const val NAME = "Silkscreen-Bold.ttf"
    const val PIXEL = "Silkscreen-Regular.ttf"
    const val TEXT = "DotGothic16-Regular.ttf"

    /** How a font file is read; the tests read the Flutter project's. */
    var load: (String) -> Typeface? = { null }

    private val cache = mutableMapOf<String, Typeface>()

    fun get(context: Context, name: String): Typeface = synchronized(cache) {
        cache.getOrPut(name) {
            load(name) ?: try {
                Typeface.createFromAsset(context.assets, "flutter_assets/assets/fonts/$name")
            } catch (e: RuntimeException) {
                Typeface.DEFAULT
            }
        }
    }
}
