# PlanetaryTransit Engine

![Program Interface](screenshot.jpg)

A high-precision astronomical calculation engine developed in Delphi, designed to compute planetary transits, aspects, ingresses, and stations with rigorous accuracy using the Swiss Ephemeris library.

## 🚀 Overview

**PlanetaryTransit** is a specialized VCL application that scans time intervals to detect specific astronomical events. Unlike standard astrological software that often uses approximate orbs for display, this engine focuses on finding the **exact moment** (down to the second) when a geometric relationship occurs.

It supports:
* **Planetary Aspects:** Traditional longitude aspects (Conjunction, Square, Trine, etc.) and declination aspects (Parallel, Contra-Parallel).
* **Ingresses:** Exact moment a planet enters a new Zodiac Sign.
* **Stations:** Precise detection of Retrograde (Rx) and Direct (Dir) stations where speed is zero.
* **Retrograde Motion:** Visual indication of retrograde status in position data.

## 🛠️ Technology Stack

* **Language:** Object Pascal (Delphi)
* **Framework:** VCL (Visual Component Library)
* **Core Physics Library:** [Swiss Ephemeris](https://www.astro.com/swisseph/) (`swedll32.dll`)
* **Dependencies:** Standard Delphi Libraries (`System.Math`, `System.DateUtils`, `Generics.Collections`). No third-party VCL components required.

## 📐 Mathematical Methodology

The engine employs a hybrid numerical approach to solve the fundamental astronomical problem: finding the roots of the function $f(t) = 0$, where $f(t)$ represents the difference between a planetary relationship and a target angle.

### 1. Interval Scanning (The "Coarse" Search)
The system iterates through the user-defined time range using a fixed step $\Delta t$ (default: 30 minutes).
For every step, it calculates the state of all bodies at time $T_1$ and $T_2 = T_1 + \Delta t$.

An event is detected if the mathematical sign of the relative position changes within the interval:
$$(Pos(T_1) - Target) \times (Pos(T_2) - Target) < 0$$

### 2. Numerical Refinement (The "Fine" Search)
Once an event is bracketed in $[T_1, T_2]$, the engine triggers a hybrid **Newton-Raphson / Bisection** solver to converge on the exact time $t_{exact}$.

**The Newton-Raphson Step:**
$$t_{new} = t_{current} - \frac{f(t_{current})}{f'(t_{current})}$$
Where $f'(t)$ is the relative velocity between the two bodies (calculated natively by Swiss Ephemeris).

**The Hybrid Safety:**
If Newton's method overshoots or fails to converge (common near stations where speed $\approx 0$), the algorithm automatically falls back to **Bisection** to guarantee stability. The loop runs for 15 iterations or until the error is $< 0.00001^\circ$.

### 3. Special Logic Handlers
* **Ingresses:** The target value is dynamic. It handles the 360°/0° discontinuity (Pisces $\leftrightarrow$ Aries) and correctly identifies the destination sign even during retrograde reentry.
* **Stations:** Instead of positions, the solver searches for the root of the **Velocity** function ($v(t) = 0$).

## 💻 Logic & Architecture

The project is contained within a single unit (`Unit1.pas`) for portability.

### Core Structures
* **TBodyState:** Caches computed data (Julian Day, Longitude, Latitude, Speed, Declination) to minimize DLL calls.
* **TTransitEvent:** Stores the final event data (Time, Type, Bodies involved, Orb, Description).

### Main Loop (`ComputeTransits`)
1.  **Initialization:** Converts Local Time to Universal Time (UT) Julian Days.
2.  **State Update:** Updates planetary positions for the current time window.
3.  **Detection Pipeline:**
    * **Ingress Check:** Compares integer sign indices (`Sign1 <> Sign2`).
    * **Station Check:** Compares speed signs (`Spd1 * Spd2 < 0`).
    * **Aspect Check:** Iterates through all planet pairs and all defined aspect angles (including mirrors).
4.  **Event Recording:** Events found are added to a generic list `TList<TTransitEvent>`.
5.  **Final Sort:** The list is sorted chronologically before display.

## 📋 Features & Output Format

The output is formatted for high readability and technical verification:

```text
DATA/HORA - [PLANETAS] - Pos. PLANET 1 - Pos. PLANET 2 - ORBE
------------------------------------------------------------------
03/01/2025 14:04:27 - [MOON QCX MAR] -  0°59'38" PIS -  0°59'38"r LEO - 0,00001
06/01/2025 08:12:39 - [MAR -> CAN]   - 29°59'33"r CAN - - 0,00000
15/01/2025 10:00:00 - [MER STATION Dir] - 12°34'10" CAP - - 0,00000

* **'r' Marker:** Indicates Retrograde motion at the exact moment of the aspect.
* **Orb:** Shows the residual precision of the calculation (aiming for $0.00000$).

## 📦 Installation

1. Clone this repository.
2. Ensure `swedll32.dll` and the Ephemeris files (`*.se1`) are in the project directory.
    > **Note:** Without ephemeris files, the DLL will run in Moshier (analytic) mode, which is less precise but functional.
3. Open the project in **Delphi 10.x** or higher.
4. Build and Run.

## 📄 License

This project uses the Swiss Ephemeris. Please refer to [Astro.com](https://www.astro.com/swisseph/) for licensing details regarding commercial use of the Swiss Ephemeris. This code itself is provided as-is for educational and personal use.