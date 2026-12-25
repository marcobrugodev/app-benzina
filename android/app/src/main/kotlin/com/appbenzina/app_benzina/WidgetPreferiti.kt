package com.appbenzina.app_benzina

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.os.Bundle
import android.util.Log
import android.view.View
import android.widget.RemoteViews
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.util.Locale
import java.util.TimeZone
import kotlin.concurrent.thread

/**
 * I prezzi dei preferiti sulla schermata del telefono.
 *
 * L'app salva quali mostrare (servizio_widget.dart); qui si rileggono i prezzi
 * da internet ogni 6 ore, anche se l'app non viene aperta.
 */
class WidgetPreferiti : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        disegnaTutti(context)
        val attesa = goAsync()
        thread {
            try {
                if (scarica(context)) disegnaTutti(context)
            } catch (e: Exception) {
                // Senza rete restano i prezzi di prima, con la loro data.
                Log.w("WidgetPreferiti", "Prezzi non aggiornati: ${e.javaClass.simpleName}")
            } finally {
                attesa.finish()
            }
        }
    }

    override fun onAppWidgetOptionsChanged(
        context: Context, manager: AppWidgetManager, id: Int, opzioni: Bundle,
    ) = disegna(context, manager, id)

    companion object {
        private const val CHIAVE = "flutter.widget"
        private const val PEZZI = 500
        private const val VECCHIO_MINUTI = 8 * 24 * 60

        private fun salvati(context: Context) =
            context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)

        fun disegnaTutti(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            manager.getAppWidgetIds(ComponentName(context, WidgetPreferiti::class.java))
                .forEach { disegna(context, manager, it) }
        }

        private fun disegna(context: Context, manager: AppWidgetManager, id: Int) {
            val dati = try {
                JSONObject(salvati(context).getString(CHIAVE, null) ?: "{}")
            } catch (_: Exception) {
                JSONObject()
            }
            val righe = dati.optJSONArray("righe") ?: JSONArray()
            val vista = RemoteViews(context.packageName, R.layout.widget_preferiti)
            val vuoto = righe.length() == 0
            vista.setViewVisibility(R.id.vuoto, if (vuoto) View.VISIBLE else View.GONE)
            vista.setViewVisibility(R.id.righe, if (vuoto) View.GONE else View.VISIBLE)
            vista.setTextViewText(R.id.carburante, dati.optString("gruppo", "App Benzina"))
            val data = dati.optString("data").split("-")
            vista.setTextViewText(
                R.id.fonte,
                if (vuoto || data.size != 3) "" else "MIMIT · ${data[2]}/${data[1]}",
            )

            // Tante righe quante ne stanno: 42dp l'una, sotto l'intestazione.
            val altezza = manager.getAppWidgetOptions(id)
                .getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 110)
            val quante = ((altezza - 40) / 42).coerceIn(1, 6)
            vista.removeAllViews(R.id.righe)
            for (i in 0 until minOf(quante, righe.length())) {
                val r = righe.getJSONObject(i)
                val riga = RemoteViews(context.packageName, R.layout.widget_riga)
                val vecchio = adesso() - r.optLong("comunicato") > VECCHIO_MINUTI
                riga.setTextViewText(R.id.nome, r.optString("nome"))
                riga.setTextViewText(
                    R.id.via,
                    when {
                        vecchio -> "Prezzo vecchio"
                        r.optBoolean("self", true) -> r.optString("via")
                        else -> "Servito · ${r.optString("via")}"
                    },
                )
                riga.setTextViewText(
                    R.id.prezzo,
                    String.format(Locale.ITALY, "%.3f", r.optInt("prezzo") / 1000.0),
                )
                riga.setTextColor(
                    R.id.prezzo,
                    context.getColor(if (vecchio) R.color.widget_tenue else R.color.widget_testo),
                )
                vista.addView(R.id.righe, riga)
            }

            context.packageManager.getLaunchIntentForPackage(context.packageName)?.let {
                vista.setOnClickPendingIntent(
                    android.R.id.background,
                    PendingIntent.getActivity(context, 0, it, PendingIntent.FLAG_IMMUTABLE),
                )
            }
            manager.updateAppWidget(id, vista)
        }

        /** Minuti dal 1970 in ora italiana, come nei dati del ministero. */
        private fun adesso(): Long {
            val ora = System.currentTimeMillis()
            return (ora + TimeZone.getTimeZone("Europe/Rome").getOffset(ora)) / 60000
        }

        /** Vero se è cambiato qualcosa. */
        private fun scarica(context: Context): Boolean {
            val prima = salvati(context).getString(CHIAVE, null) ?: return false
            val dati = JSONObject(prima)
            val base = dati.optString("indirizzo")
            if (!base.startsWith("https://")) return false
            val righe = dati.getJSONArray("righe")
            val pezzi = HashMap<Int, JSONObject>()
            for (i in 0 until righe.length()) {
                val r = righe.getJSONObject(i)
                val id = r.getInt("id")
                val pezzo = pezzi.getOrPut(id % PEZZI) { leggi("${base}storico/${id % PEZZI}.json") }
                // Mai tornare indietro rispetto a quello che sa gia' l'app.
                if (pezzo.getString("data") < dati.getString("data")) return false
                val serie = pezzo.getJSONObject("impianti").optJSONArray("$id") ?: continue
                for (k in 0 until serie.length()) {
                    val s = serie.getJSONArray(k)
                    if (s.getString(0) != r.getString("carburante") ||
                        (s.getInt(1) == 1) != r.getBoolean("self") || s.isNull(3)
                    ) continue
                    val cambi = s.getJSONArray(2)
                    val prezzo = cambi.getInt(cambi.length() - 1)
                    if (prezzo > 0) r.put("prezzo", prezzo).put("comunicato", s.getLong(3))
                }
            }
            pezzi.values.firstOrNull()?.let { dati.put("data", it.getString("data")) }
            val ordinate = (0 until righe.length()).map { righe.getJSONObject(it) }
                .sortedWith(compareBy({ adesso() - it.optLong("comunicato") > VECCHIO_MINUTI }, { it.optInt("prezzo") }))
            dati.put("righe", JSONArray(ordinate))
            // Se intanto l'app ha salvato altro, vince l'app.
            if (salvati(context).getString(CHIAVE, null) != prima) return false
            salvati(context).edit().putString(CHIAVE, dati.toString()).commit()
            return true
        }

        private fun leggi(indirizzo: String): JSONObject {
            val c = URL(indirizzo).openConnection() as HttpURLConnection
            c.connectTimeout = 4000
            c.readTimeout = 4000
            try {
                if (c.responseCode != 200) throw java.io.IOException("Risposta ${c.responseCode}")
                return JSONObject(c.inputStream.bufferedReader().readText())
            } finally {
                c.disconnect()
            }
        }
    }
}
