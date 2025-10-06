import pandas as pd
import matplotlib.pyplot as plt
import numpy as np

print("hello")


file_path = "../../OUT/1C/Nombre Affaire par District aff.csv"

# Chargement des données CSV
data = pd.read_csv(file_path)


districts = data["nom_district"]
affaires_2022 = data["affaires_totales_2022"]
affaires_2023 = data["affaires_totales_2023"]

bar_width = 0.35
index = np.arange(len(districts))

fig, ax = plt.subplots(figsize=(10, 6))

bars_2022 = ax.bar(
    index - bar_width / 2, affaires_2022, bar_width, label="2022", color="skyblue"
)

bars_2023 = ax.bar(
    index + bar_width / 2, affaires_2023, bar_width, label="2023", color="orange"
)

ax.set_xlabel("Districts")
ax.set_ylabel("Affaires Totales")
ax.set_title("Comparaison des affaires totales par district pour 2022 et 2023")
ax.set_xticks(index)
ax.set_xticklabels(districts, rotation=45, ha="right")
ax.legend()

plt.tight_layout()
plt.savefig("Figure_1C.png")
