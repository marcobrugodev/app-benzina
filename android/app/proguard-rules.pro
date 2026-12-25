# Usato solo nella versione release. Flutter lo legge da solo.
# WorkManager (richiesto dalla pubblicita') crea il suo database Room cercando
# la classe per nome: senza questa regola l'app si chiude appena aperta.
-keep class * extends androidx.room.RoomDatabase { <init>(); }
