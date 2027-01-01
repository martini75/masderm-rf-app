package com.sharifjano.masdermrf.kit

// Fuente: manual oficial del RF Face Device Plus (modelo JC-F2610) y centro de ayuda de Masderm.
// Es una copia en Kotlin de MasdermKit/DeviceKnowledge. No cambies estos datos sin volver a mirar
// el manual, y cámbialos siempre en los dos sitios.

import kotlinx.serialization.Serializable

enum class LimitGroup { RADIOFREQUENCY, NON_RADIOFREQUENCY, COOL }

enum class TreatmentZone(val displayName: String) {
    FACE_AND_NECK("Rostro y cuello"),
    EYE_CONTOUR("Solo contorno de ojos"),
    NECK_AND_JAW("Cuello y mandíbula"),
    FACE_AND_CONTOUR("Rostro y contorno"),
}

/** Las 7 funciones del aparato, en el orden en que el botón de encendido las recorre. */
@Serializable
enum class DeviceFunction(
    val limitGroup: LimitGroup,
    val zone: TreatmentZone,
    val technologies: List<String>,
    /** Identificador del producto recomendado en products.json. En COOL es opcional. */
    val recommendedProductID: String?,
    val usageNote: String? = null,
) {
    CLEAN(
        LimitGroup.RADIOFREQUENCY, TreatmentZone.FACE_AND_NECK,
        listOf("RF", "Vibración de alta frecuencia", "Ion positivo", "LED roja"), "rf-cleanmas",
        "Con disco de algodón si hay maquillaje. No necesita aclarado.",
    ),
    IMPORT(
        LimitGroup.RADIOFREQUENCY, TreatmentZone.FACE_AND_NECK,
        listOf("RF", "Vibración pulsada", "Ion negativo", "LED roja"), "rf-facial-cream",
    ),
    RF(
        LimitGroup.RADIOFREQUENCY, TreatmentZone.FACE_AND_NECK,
        listOf("RF", "EMS", "Vibración pulsada", "LED roja"), "rf-facial-cream",
    ),
    EYE(
        LimitGroup.RADIOFREQUENCY, TreatmentZone.EYE_CONTOUR,
        listOf("RF", "EMS de frecuencia variable", "Vibración larga", "LED roja"), "rf-eyemas",
        "Solo contorno de ojos. Nunca sobre el párpado superior ni el globo ocular.",
    ),
    EMS(
        LimitGroup.NON_RADIOFREQUENCY, TreatmentZone.FACE_AND_NECK,
        listOf("EMS de frecuencia variable", "Vibración larga", "LED roja"), "rf-facial-cream",
    ),
    JAW(
        LimitGroup.NON_RADIOFREQUENCY, TreatmentZone.NECK_AND_JAW,
        listOf("EMS", "Vibración larga", "LED roja"), "rf-facial-cream",
    ),
    COOL(
        LimitGroup.COOL, TreatmentZone.FACE_AND_CONTOUR,
        listOf("Frío a 16 °C"), null,
        "Frío a 16 °C, sin vibración ni niveles. Puede usarse a diario.",
    );

    /** Nombre tal y como aparece en el aparato. */
    val displayName: String get() = name
    val usesRadiofrequency: Boolean get() = limitGroup == LimitGroup.RADIOFREQUENCY

    /** Todas vibran y tienen niveles salvo COOL. */
    val vibrates: Boolean get() = this != COOL
    val hasLevels: Boolean get() = this != COOL

    /** Siguiente función en el ciclo del aparato (tras COOL se apaga). */
    val next: DeviceFunction? get() = entries.getOrNull(ordinal + 1)
}

/** Ficha técnica y comportamiento real del aparato. */
object DeviceSpec {
    const val MODEL = "JC-F2610"

    /** Autonomía aproximada con la batería llena. */
    const val BATTERY_LIFE_SECONDS = 2 * 60 * 60
    val levels = 1..3

    /** Cada función dura 4 minutos, con un pitido a la mitad. */
    const val FUNCTION_DURATION_SECONDS = 4 * 60
    const val HALFWAY_BEEP_SECONDS = 2 * 60

    /** Si no se pulsa el botón para pasar a la siguiente función, se apaga en 1 minuto. */
    const val AUTO_OFF_SECONDS = 60
}

/** Límites de seguridad del manual. Son reglas duras: la app nunca permite saltarlas. */
object SafetyLimits {
    const val MAX_SESSION_SECONDS = 20 * 60
    const val MAX_SESSIONS_PER_DAY = 1
    const val MAX_RADIOFREQUENCY_SECONDS = 8 * 60
    const val MAX_NON_RADIOFREQUENCY_SECONDS = 8 * 60
    const val MAX_COOL_SECONDS = 4 * 60

    /** Las sesiones con funciones distintas de COOL van en noches alternas: nunca dos días seguidos. */
    const val MIN_DAYS_BETWEEN_FULL_SESSIONS = 2

    /** Unas 3 por semana. Con noches alternas nunca pueden ser más de 4 en 7 días. */
    const val MAX_FULL_SESSIONS_PER_ROLLING_WEEK = 4

    /** Una misma función como máximo 2 veces seguidas (p. ej. RF + RF = 8 min). */
    const val MAX_CONSECUTIVE_REPEATS_OF_FUNCTION = 2

    /** Tras bótox, hilos tensores u otra intervención estética, esperar al menos 1 mes. */
    const val MONTHS_TO_WAIT_AFTER_AESTHETIC_PROCEDURE = 1

    /** Repetir el cuestionario de contraindicaciones cada 6 meses. */
    const val CONTRAINDICATION_RECHECK_MONTHS = 6

    fun maxSeconds(group: LimitGroup): Int = when (group) {
        LimitGroup.RADIOFREQUENCY -> MAX_RADIOFREQUENCY_SECONDS
        LimitGroup.NON_RADIOFREQUENCY -> MAX_NON_RADIOFREQUENCY_SECONDS
        LimitGroup.COOL -> MAX_COOL_SECONDS
    }
}

/** Causas exactas del manual. Si se marca alguna, la app no planifica sesiones con el aparato. */
@Serializable
enum class Contraindication(val question: String) {
    PREGNANCY_BREASTFEEDING_OR_MINOR("¿Estás embarazada, en periodo de lactancia o eres menor de edad?"),
    IMPLANTED_MEDICAL_DEVICE("¿Llevas algún dispositivo médico electrónico, marcapasos o desfibrilador?"),
    ARRHYTHMIA_OR_HEART_DISEASE("¿Tienes arritmia o una cardiopatía grave?"),
    SKIN_ALLERGY_OR_DISEASE("¿Tienes alergias o enfermedades de la piel (úlceras, eczema, quemaduras, cicatrización anormal)?"),
    SYSTEMIC_DISEASE("¿Tienes diabetes, lupus, porfiria, insuficiencia cardíaca congestiva, enfermedades hemorrágicas o inmunosupresión?"),
    METAL_IMPLANTS_PIERCINGS_OR_LESIONS("¿Tienes implantes metálicos, piercings o lesiones sospechosas en la zona?"),
    RADIOTHERAPY_OR_CHEMOTHERAPY("¿Estás recibiendo radioterapia o quimioterapia?"),
    HEAT_SENSITIVE_DISEASE("¿Tienes alguna enfermedad sensible al calor, como el herpes simple recurrente?"),
}

const val LEGAL_NOTICE = "App no oficial. No sustituye el consejo médico. Sigue siempre el manual del aparato."
