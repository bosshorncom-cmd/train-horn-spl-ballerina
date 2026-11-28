import ballerina/test;

function close(float actual, float expected, float tol) {
    float diff = actual > expected ? actual - expected : expected - actual;
    test:assertTrue(diff <= tol, string `${actual} vs ${expected} (tolerance ${tol})`);
}

@test:Config {}
function inverseSquareDoubling() returns error? {
    close(check geometricAttenuationDb(1.0, 2.0), 6.0206, 1e-3);
    close(check geometricAttenuationDb(1.0, 10.0), 20.0, 1e-9);
    close(check geometricAttenuationDb(10.0, 1.0), -20.0, 1e-9);
}

type Checkpoint [float, float, float, float, float];

// (temperature C, RH %, kPa, Hz, expected dB/km): ISO 9613-1 checkpoints shared with the Swift
// TrainHornSPL and Rust train-horn-spl ports.
final readonly & Checkpoint[] checkpoints = [
    [20.0, 50.0, 101.325, 100.0, 0.294],
    [20.0, 50.0, 101.325, 1000.0, 4.66],
    [20.0, 50.0, 101.325, 10000.0, 158.8],
    [20.0, 50.0, 101.325, 100000.0, 3280.0],
    [20.0, 70.0, 101.325, 1000.0, 4.98],
    [20.0, 70.0, 101.325, 10000.0, 117.5],
    [0.0, 50.0, 101.325, 1000.0, 6.83],
    [0.0, 50.0, 101.325, 10000.0, 172.1],
    [30.0, 80.0, 101.325, 1000.0, 7.41],
    [30.0, 80.0, 101.325, 10000.0, 80.70],
    [20.0, 50.0, 80.0, 1000.0, 4.62],
    [20.0, 5.0, 101.325, 1000.0, 26.51],
    [20.0, 5.0, 101.325, 4000.0, 64.48],
    [-20.0, 50.0, 101.325, 1000.0, 9.14]
];

@test:Config {}
function iso9613Checkpoints() returns error? {
    foreach Checkpoint cp in checkpoints {
        float got = check alphaDbPerKilometre(cp[3], {temperatureC: cp[0], humidityPercent: cp[1], pressureKPa: cp[2]});
        float tol = 0.01 * cp[4] > 0.01 ? 0.01 * cp[4] : 0.01;
        close(got, cp[4], tol);
    }
}

@test:Config {}
function relaxationFrequencies20C() returns error? {
    [float, float] [o, n] = check relaxationFrequencies({humidityPercent: 50.0});
    close(o, 35413.9, 35413.9 * 0.002);
    close(n, 331.9, 331.9 * 0.002);
}

@test:Config {}
function aWeightingReferencePoints() returns error? {
    close(check aWeightingDb(1000.0), 0.0, 0.05);
    close(check aWeightingDb(100.0), -19.1, 0.1);
    close(check aWeightingDb(400.0), -4.8, 0.1);
    close(check aWeightingDb(10000.0), -2.5, 0.1);
}

@test:Config {}
function splReadmeExample() returns error? {
    Estimate e = check spl(120.0, 1.0, 100.0, 400.0);
    close(e.geometricDb, 40.0, 1e-9);
    close(e.splDb, 79.78, 0.05);
    close(e.absorptionDb, 0.215, 0.01);
    close(<float>e.alphaDbPerKm, 2.173, 0.01);
}

@test:Config {}
function splWithoutFrequencyHasNoAbsorption() returns error? {
    Estimate e = check spl(120.0, 1.0, 100.0);
    close(e.splDb, 80.0, 1e-9);
    test:assertEquals(e.alphaDbPerKm, ());
    test:assertEquals(e.absorptionDb, 0.0);
}

@test:Config {}
function distanceInvertsSpl() returns error? {
    Estimate d = check distanceForLevel(90.0, 120.0, 1.0, 400.0);
    close(d.splDb, 90.0, 1e-6);
    Estimate back = check spl(120.0, 1.0, d.distanceM, 400.0);
    close(back.splDb, 90.0, 1e-6);
    close(d.distanceM, 31.383, 0.01);
    Estimate d0 = check distanceForLevel(90.0, 120.0, 1.0);
    close(d0.distanceM, 31.6228, 1e-3);
}

@test:Config {}
function combinedLevels() {
    close(combinedLevelDb([100.0, 100.0]), 103.0103, 1e-3);
    test:assertTrue(combinedLevelDb([]) < -1e300);
}

@test:Config {}
function rejectsBadInput() {
    test:assertTrue(spl(120.0, 0.0, 10.0) is error);
    test:assertTrue(spl(120.0, 1.0, -5.0) is error);
    test:assertTrue(alphaDbPerMetre(0.0) is error);
    test:assertTrue(alphaDbPerMetre(400.0, {humidityPercent: 120.0}) is error);
    test:assertTrue(aWeightingDb(-1.0) is error);
    test:assertTrue(distanceForLevel(90.0, 120.0, 0.0) is error);
}
