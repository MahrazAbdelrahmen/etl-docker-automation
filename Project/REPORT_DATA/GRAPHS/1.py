import pandas as pd
import matplotlib.pyplot as plt
import numpy as np

file_path = "../../OUT/1/Nombre Affaire Global par District aff.csv"
data = pd.read_csv(file_path)

districts = data["nom_district"]
affaires = data["affaires_totales"]

bar_width = 0.35
index = np.arange(len(districts))

fig, ax = plt.subplots(figsize=(10, 6))

bars_2022 = ax.bar(
    index - bar_width / 2, affaires, bar_width, label="affaires", color="skyblue"
)


ax.set_xlabel("Districts")
ax.set_ylabel("Affaires Totales")
ax.set_title("Affaires totales par District")
ax.set_xticks(index)
ax.set_xticklabels(districts, rotation=45, ha="right")
ax.legend()

plt.tight_layout()
plt.savefig("Figure_1.png")
