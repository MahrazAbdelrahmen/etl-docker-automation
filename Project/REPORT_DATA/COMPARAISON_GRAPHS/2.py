import pandas as pd
import matplotlib.pyplot as plt
import numpy as np

file_path = "../../OUT/9C/Delai Traitement Global par Region days.csv"
data = pd.read_csv(file_path)

districts = data["nom_region"]
delai_traitement_2022 = data["delai_traitement_2022"]
delai_traitement_2023 = data["delai_traitement_2023"]

bar_width = 0.35
index = np.arange(len(districts))

fig, ax = plt.subplots(figsize=(10, 6))

bars_2022 = ax.bar(
    index - bar_width / 2,
    delai_traitement_2022,
    bar_width,
    label="2022",
    color="skyblue",
)

bars_2023 = ax.bar(
    index + bar_width / 2,
    delai_traitement_2023,
    bar_width,
    label="2023",
    color="orange",
)

ax.set_xlabel("Region")
ax.set_ylabel("Delai Traitement (JOURS)")
ax.set_title(
    "Comparaison des délais de traitement par district pour 2022 et 2023 (JOURS)"
)
ax.set_xticks(index)
ax.set_xticklabels(districts, rotation=45, ha="right")
ax.legend()

plt.tight_layout()
plt.savefig("Figure_2C.png")
