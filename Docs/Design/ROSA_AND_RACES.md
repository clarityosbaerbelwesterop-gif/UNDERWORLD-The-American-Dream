# Street races and Rosa's shop – Los Angeles · **DRAFT – owner review**

All names, lines and amounts are proposals; story canon is untouched. Data: list `LA` in `GodotProject/Data/World/neighborhood_jobs.json`. Code: `race_job.gd`, `road_driver.gd`, `rosa_job.gd`.

## Races
Stop on the yellow marker in any car. Three rivals, countdown, flares mark the next gate, a chequered banner the finish. Only a win counts and opens the next race; second and third place still pay. All races can be repeated.

| ID | Title | Opens | Route | Prize 1 / 2 / 3 |
|---|---|---|---|---|
| race_01 | Hollow Loop | after the arrival | 2 laps around East Hollow | $800 / 300 / 100 |
| race_02 | Crestmont Sprint | win race_01, The Route done | sprint through Crestmont | $1,500 / 500 / 200 |
| race_03 | Harbor After Dark | win race_02, Dead Drop done | sprint through the Harbor | $3,000 / 1,000 / 300 |

A race is lost when the car is wrecked or left behind, or when Jason stays far off the route.

## Rosa's shop
| ID | Title | What happens | Reward |
|---|---|---|---|
| rosa_01 | Closing Time | Los Cuervos want half the register. Three crews arrive by van; the shop must stand. | $900 |
| rosa_02 | The Collector | Follow the collector's van. Too close: he notices. Too far: he is gone. Take the ledger at the drop. | $1,000 |
| rosa_03 | Whose Block Is It | Burn the ledger with Rosa, or sell it to Marco. | see below |

The choice stays for the whole campaign:
- **Rosa:** no money, but food is free in every open liquor store.
- **Marco:** $3,000, and the same shops charge double.

## Open for the owner
- Names (Dez, Pilar, Smoke, Rook), Rosa's lines, and whether the choice should matter in the main story.
- Races use the normal cars; tuning and pink slips are not built.
