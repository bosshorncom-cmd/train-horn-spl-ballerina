import ballerina/lang.'float as floats;

# Standard atmospheric pressure in kilopascals (ISO 9613-1).
public const float REFERENCE_PRESSURE_KPA = 101.325;

const float REFERENCE_TEMPERATURE_K = 293.15;
const float TRIPLE_POINT_K = 273.16;

# Atmospheric conditions for the ISO 9613-1 absorption model.
#
# + temperatureC - air temperature in degrees Celsius
# + humidityPercent - relative humidity in percent (0 to 100)
# + pressureKPa - ambient pressure in kilopascals
public type Atmosphere record {|
    float temperatureC = 20.0;
    float humidityPercent = 70.0;
    float pressureKPa = REFERENCE_PRESSURE_KPA;
|};

# A free-field sound-level estimate.
#
# + splDb - estimated sound-pressure level in dB
# + distanceM - distance the estimate applies to, in metres
# + geometricDb - inverse-square spreading loss relative to the reference distance, in dB
# + absorptionDb - ISO 9613-1 absorption over the extra path, in dB (0 when no frequency was given)
# + alphaDbPerKm - attenuation coefficient used in dB per kilometre, or () when absorption was not applied
public type Estimate record {|
    float splDb;
    float distanceM;
    float geometricDb;
    float absorptionDb;
    float? alphaDbPerKm;
|};

function positive(string name, float value) returns float|error {
    if value > 0.0 && !value.isInfinite() {
        return value;
    }
    return error(string `${name} must be > 0 (got ${value})`);
}

function validate(Atmosphere atm) returns error? {
    _ = check positive("temperatureK", atm.temperatureC + 273.15);
    _ = check positive("pressureKPa", atm.pressureKPa);
    if atm.humidityPercent < 0.0 || atm.humidityPercent > 100.0 {
        return error(string `humidityPercent must be in 0..100 (got ${atm.humidityPercent})`);
    }
}

# Water-vapour molar concentration `h`, in percent (ISO 9613-1 annex B).
#
# + atm - atmospheric conditions
# + return - water-vapour concentration in percent, or an error for invalid conditions
public function waterVapourPercent(Atmosphere atm = {}) returns float|error {
    check validate(atm);
    float tK = atm.temperatureC + 273.15;
    float c = -6.8346 * floats:pow(TRIPLE_POINT_K / tK, 1.261) + 4.6151;
    return atm.humidityPercent * floats:pow(10.0, c) / (atm.pressureKPa / REFERENCE_PRESSURE_KPA);
}

# Oxygen and nitrogen vibrational relaxation frequencies in hertz.
#
# + atm - atmospheric conditions
# + return - `[oxygen, nitrogen]` relaxation frequencies, or an error for invalid conditions
public function relaxationFrequencies(Atmosphere atm = {}) returns [float, float]|error {
    float h = check waterVapourPercent(atm);
    float pr = atm.pressureKPa / REFERENCE_PRESSURE_KPA;
    float tr = (atm.temperatureC + 273.15) / REFERENCE_TEMPERATURE_K;
    float fo = pr * (24.0 + 4.04e4 * h * (0.02 + h) / (0.391 + h));
    float fn = pr * floats:pow(tr, -0.5) * (9.0 + 280.0 * h * floats:exp(-4.170 * (floats:pow(tr, -1.0 / 3.0) - 1.0)));
    return [fo, fn];
}

# Pure-tone attenuation coefficient in dB per metre (ISO 9613-1:1993).
#
# + frequencyHz - frequency in hertz (> 0)
# + atm - atmospheric conditions
# + return - attenuation in dB/m, or an error for invalid input
public function alphaDbPerMetre(float frequencyHz, Atmosphere atm = {}) returns float|error {
    float f = check positive("frequencyHz", frequencyHz);
    [float, float] [fo, fn] = check relaxationFrequencies(atm);
    float t = atm.temperatureC + 273.15;
    float pr = atm.pressureKPa / REFERENCE_PRESSURE_KPA;
    float tr = t / REFERENCE_TEMPERATURE_K;
    float classical = 1.84e-11 / pr * floats:sqrt(tr);
    float relax = floats:pow(tr, -2.5) * (
        0.01275 * floats:exp(-2239.1 / t) * (fo / (fo * fo + f * f))
        + 0.1068 * floats:exp(-3352.0 / t) * (fn / (fn * fn + f * f)));
    return 8.686 * f * f * (classical + relax);
}

# Pure-tone attenuation coefficient in dB per kilometre (the unit of ISO 9613-1 Table 1).
#
# + frequencyHz - frequency in hertz (> 0)
# + atm - atmospheric conditions
# + return - attenuation in dB/km, or an error for invalid input
public function alphaDbPerKilometre(float frequencyHz, Atmosphere atm = {}) returns float|error {
    return 1000.0 * check alphaDbPerMetre(frequencyHz, atm);
}

# IEC 61672-1 A-weighting at a single frequency.
#
# + frequencyHz - frequency in hertz (> 0)
# + return - A-weighting in dB, or an error for invalid input
public function aWeightingDb(float frequencyHz) returns float|error {
    float f = check positive("frequencyHz", frequencyHz);
    float f1 = 20.6;
    float f2 = 107.7;
    float f3 = 737.9;
    float f4 = 12194.0;
    float s = f * f;
    float ra = (f4 * f4 * s * s)
        / ((s + f1 * f1) * floats:sqrt((s + f2 * f2) * (s + f3 * f3)) * (s + f4 * f4));
    return 20.0 * floats:log10(ra) + 2.0;
}

# Inverse-square attenuation between two distances: `20 * log10(target / reference)`.
# A positive result means quieter.
#
# + referenceM - reference distance in metres (> 0)
# + targetM - target distance in metres (> 0)
# + return - attenuation in dB, or an error for invalid input
public function geometricAttenuationDb(float referenceM, float targetM) returns float|error {
    float r0 = check positive("referenceM", referenceM);
    float r = check positive("targetM", targetM);
    return 20.0 * floats:log10(r / r0);
}

# Estimates the level at `targetM` from a free-field level measured at `referenceM`.
# This is a first-order estimate: no ground effect, reflections, barriers, wind, turbulence
# or temperature gradients, and a train horn is broadband while ISO 9613-1 is a pure-tone model.
#
# + sourceDb - level at the reference distance, in dB
# + referenceM - distance at which `sourceDb` was measured, in metres
# + targetM - distance to estimate, in metres
# + frequencyHz - optional pure-tone frequency for the absorption term
# + atm - atmospheric conditions for the absorption term
# + return - the estimate, or an error for invalid input
public function spl(float sourceDb, float referenceM, float targetM, float? frequencyHz = (),
        Atmosphere atm = {}) returns Estimate|error {
    float geometric = check geometricAttenuationDb(referenceM, targetM);
    float absorption = 0.0;
    float? alphaKm = ();
    if frequencyHz is float {
        float alpha = check alphaDbPerMetre(frequencyHz, atm);
        absorption = alpha * (targetM - referenceM);
        alphaKm = alpha * 1000.0;
    }
    return {
        splDb: sourceDb - geometric - absorption,
        distanceM: targetM,
        geometricDb: geometric,
        absorptionDb: absorption,
        alphaDbPerKm: alphaKm
    };
}

# Solves for the free-field distance at which the estimated level equals `targetDb`
# (bisection in log-distance; the level falls monotonically with distance).
#
# + targetDb - level to solve for, in dB
# + sourceDb - level at the reference distance, in dB
# + referenceM - distance at which `sourceDb` was measured, in metres
# + frequencyHz - optional pure-tone frequency for the absorption term
# + atm - atmospheric conditions for the absorption term
# + return - the estimate at the solved distance, or an error if there is no solution
public function distanceForLevel(float targetDb, float sourceDb, float referenceM, float? frequencyHz = (),
        Atmosphere atm = {}) returns Estimate|error {
    float r0 = check positive("referenceM", referenceM);
    float alpha = 0.0;
    if frequencyHz is float {
        alpha = check alphaDbPerMetre(frequencyHz, atm);
    }
    function (float) returns float residual = r => sourceDb - 20.0 * floats:log10(r / r0) - alpha * (r - r0) - targetDb;
    float low = 1e-9;
    float high = r0 > 1.0 ? r0 : 1.0;
    if residual(high) > 0.0 {
        boolean bracketed = false;
        foreach int _ in 0 ..< 128 {
            high = high * 2.0;
            if residual(high) <= 0.0 {
                bracketed = true;
                break;
            }
        }
        if !bracketed {
            return error("no distance found for that target level");
        }
    }
    foreach int _ in 0 ..< 80 {
        float mid = floats:sqrt(low * high);
        if residual(mid) > 0.0 {
            low = mid;
        } else {
            high = mid;
        }
    }
    float r = floats:sqrt(low * high);
    return spl(sourceDb, r0, r, frequencyHz, atm);
}

# Energetic sum of levels in dB: `10 * log10(sum(10^(L/10)))`. Useful for a multi-chime horn
# whose chimes were measured separately.
#
# + levelsDb - levels in dB
# + return - combined level in dB (negative infinity for an empty list)
public function combinedLevelDb(float[] levelsDb) returns float {
    if levelsDb.length() == 0 {
        return -floats:Infinity;
    }
    float total = 0.0;
    foreach float l in levelsDb {
        total += floats:pow(10.0, l / 10.0);
    }
    return 10.0 * floats:log10(total);
}
