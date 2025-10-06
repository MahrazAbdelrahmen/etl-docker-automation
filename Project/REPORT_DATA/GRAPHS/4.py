import pandas as pd
import matplotlib.pyplot as plt
import numpy as np

file_path = "../../OUT/5/Delai Paiement Global par District days.csv"
data = pd.read_csv(file_path)

districts = data["nom_district"]
delai = data["delai_paiement"]


bar_width = 0.35
index = np.arange(len(districts))

fig, ax = plt.subplots(figsize=(10, 6))

bars_2022 = ax.bar(
    index - bar_width / 2, delai, bar_width, label="Jours", color="skyblue"
)


ax.set_xlabel("Districts")
ax.set_ylabel("Delai Traitement (JOURS)")
ax.set_title("Délais de paiement par district (JOURS)")
ax.set_xticks(index)
ax.set_xticklabels(districts, rotation=45, ha="right")
ax.legend()

plt.tight_layout()
plt.savefig("Figure_4.png")
