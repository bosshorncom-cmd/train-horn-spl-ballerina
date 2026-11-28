# train_horn_spl

A small Ballerina library for estimating how loud a train horn is at a given distance. Give it the level a horn is rated at one reference distance and it returns the level somewhere else, or the distance at which the level falls to a chosen figure.

It implements three well-documented models and nothing more:

- **Inverse-square spreading** for a free-field point source: the level drops by `20·log10(r / r0)` dB.
- **ISO 9613-1:1993 atmospheric absorption**, the pure-tone attenuation coefficient α as a function of temperature, relative humidity and pressure.
- **IEC 61672-1 A-weighting** at a single frequency.

Portable, battery-powered train horn kits are usually rated at a single reference distance (for example "150 dB at 1 m"). This library turns such a figure into a first-order estimate at another distance. The same maths is also published as a Swift package, [TrainHornSPL](https://github.com/bosshorncom-cmd/TrainHornSPL), and as a WebAssembly command-line tool; the Ballerina source is at https://github.com/bosshorncom-cmd/train-horn-spl-ballerina. It is maintained by [Horn Guns](https://hornguns.com/), which sells cordless train horn kits. The code is general and has no product data in it.

## Limits

This is a free-field estimate. It does **not** model ground effect, reflections, barriers, wind, turbulence or temperature gradients. ISO 9613-1 absorption is defined for pure tones, while a train horn is broadband, so a single-frequency result is only indicative. Manufacturer ratings are often measured close to the bell and may not be free-field. Use a calibrated sound level meter for anything that matters, and follow local rules on horn use.

## Usage

```ballerina
import ballerina/io;
import horngunnotes/train_horn_spl as spl;

public function main() returns error? {
    // A horn rated at 120 dB at 1 m, heard 100 m away at 400 Hz (defaults: 20 °C, 70 % RH, 101.325 kPa).
    spl:Estimate e = check spl:spl(120.0, 1.0, 100.0, 400.0);
    io:println(e.splDb);          // ≈ 79.78
    io:println(e.geometricDb);    // 40.0
    io:println(e.absorptionDb);   // ≈ 0.215

    // How far until the estimate falls to 90 dB?
    spl:Estimate d = check spl:distanceForLevel(90.0, 120.0, 1.0, 400.0);
    io:println(d.distanceM);      // ≈ 31.38

    // A-weighting at 400 Hz, and the energetic sum of separately measured chimes.
    io:println(check spl:aWeightingDb(400.0));          // ≈ -4.77
    io:println(spl:combinedLevelDb([112.0, 110.0, 109.0]));
}
```

Pass an `Atmosphere` record to change the conditions: `spl:spl(120.0, 1.0, 100.0, 400.0, {temperatureC: 5.0, humidityPercent: 40.0})`. Without a frequency only spreading is applied.

Invalid input (non-positive distances or frequencies, humidity outside 0–100 %, a target level that is never reached) returns an `error`.

## Functions

| Function | Purpose |
| --- | --- |
| `spl(sourceDb, referenceM, targetM, frequencyHz?, atm)` | level at `targetM` |
| `distanceForLevel(targetDb, sourceDb, referenceM, frequencyHz?, atm)` | distance at which the level falls to `targetDb` |
| `geometricAttenuationDb(referenceM, targetM)` | inverse-square loss in dB |
| `alphaDbPerMetre` / `alphaDbPerKilometre(frequencyHz, atm)` | ISO 9613-1 pure-tone absorption |
| `relaxationFrequencies(atm)`, `waterVapourPercent(atm)` | ISO 9613-1 intermediate values |
| `aWeightingDb(frequencyHz)` | IEC 61672-1 A-weighting |
| `combinedLevelDb(levelsDb)` | energetic sum of levels |

## Tests

```
bal test
```

The tests check inverse-square spreading, 14 ISO 9613-1 checkpoints (shared with the Swift and Rust ports), relaxation frequencies, A-weighting reference points, distance solving and input validation.

## Licence and contact

MIT. Questions or corrections: info@hornguns.com.
