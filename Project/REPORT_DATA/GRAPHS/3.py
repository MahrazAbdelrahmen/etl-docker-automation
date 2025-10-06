import pandas as pd
import matplotlib.pyplot as plt
import os


file_path = "../../OUT/3/ Taux Annulation Global par Region perc.csv"

for item in os.listdir("../../OUT/3"):
    print(item)

data = pd.read_csv(file_path)
regions = data["nom_region"]
taux_annule = data["taux_annulation"]


fig, ax1 = plt.subplots(figsize=(6, 6))

ax1.pie(
    taux_annule,
    labels=regions,
    autopct="%1.1f%%",
    startangle=90,
    colors=["skyblue", "orange", "lightgreen"],
)
ax1.set_title("Taux Annulation")


plt.tight_layout()
plt.show()
plt.savefig("Figure_3.png")
