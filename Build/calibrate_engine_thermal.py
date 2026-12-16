"""Audit/refit the reduced C30 thermal model; no LUT generation or source edits.

Only --refit uses training rows. Holdouts are always assessed separately. These
reference values are specification checks, not measured transient validation.
"""
import argparse
import json
import math
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[1]


def coefficients():
    source = (ROOT/'Source/FlightModel/Systems/EngineThermal.h').read_text()
    return [float(re.search(r'\b'+name+r'\s*=\s*([.\d]+)', source)[1])
            for name in ('FlowScale', 'SpeedExponent', 'PressureExponent')]


def predict(row, parameters):
    amplitude, exponent, pressure_exponent = parameters
    oat, n1, torque = row['oat_c'], row['n1_pct'], row['torque_psi']
    delta = (1-row['pa_ft']/145366.45)**(1/.190284)
    theta = (oat+273.15)/288.15
    air = amplitude*delta**pressure_exponent/math.sqrt(theta)*(n1/100/math.sqrt(theta))**exponent
    fuel = 105*delta**.35*math.sqrt(theta)+2.75*torque
    heat = fuel*.45359237/3600*43e6*.98-torque*7.209*745.699872-350
    ventilation, exchange = 2+1100*air, 8+75*air**.8
    # Closed-form equilibrium of the actual two-mass gas/wall equations with
    # reference oil metal80C. No chart interpolation or temperature clipping.
    return (heat+ventilation*oat+exchange/(exchange+10.5)*(10*oat+.5*80)) / (
        ventilation+exchange*10.5/(exchange+10.5))


def assess(rows, parameters):
    report = {}
    for split in ('fit', 'holdout'):
        errors = [predict(r, parameters)-r['reference_tot_c'] for r in rows if r['split']==split]
        report[split] = {'points': len(errors), 'rms_c': math.sqrt(sum(e*e for e in errors)/len(errors)),
                         'maximum_abs_c': max(map(abs, errors))}
    return report


def refit(rows):
    parameters, steps = [1.5, .5, .7], [.1, .2, .1]
    def loss(p):
        return sum((predict(r, p)-r['reference_tot_c'])**2 for r in rows if r['split']=='fit')
    for _ in range(300):
        changed = False
        for i in range(3):
            options = [parameters]
            for direction in (-1, 1):
                candidate = parameters[:]
                candidate[i] += direction*steps[i]
                if [1, 0, .1][i] <= candidate[i] <= [3, 3, 1.5][i]:
                    options.append(candidate)
            best = min(options, key=loss)
            if loss(best)<loss(parameters):
                parameters, changed = best, True
        if not changed:
            steps = [s*.65 for s in steps]
        if max(steps)<1e-7:
            break
    return parameters


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--refit', action='store_true', help='Print proposed coefficients; never modify source')
    args = parser.parse_args()
    rows = json.loads((ROOT/'tests/data/engine_thermal_calibration.json').read_text())['rows']
    parameters = refit(rows) if args.refit else coefficients()
    print(json.dumps({'parameters': parameters, 'assessment': assess(rows, parameters)}, indent=2))
