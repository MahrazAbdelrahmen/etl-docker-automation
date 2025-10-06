import pandas as pd
import matplotlib.pyplot as plt

file_path = "../../OUT/Taux Annulation Global par Region perc.csv"
data = pd.read_csv(file_path)
regions = data["nom_region"]
cancellation_2022 = data["taux_annulation_2022"]
cancellation_2023 = data["taux_annulation_2023"]


fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(12, 6))

ax1.pie(
    cancellation_2022,
    labels=regions,
    autopct="%1.1f%%",
    startangle=90,
    colors=["skyblue", "orange", "lightgreen"],
)
ax1.set_title("Taux Annulation 2022")

ax2.pie(
    cancellation_2023,
    labels=regions,
    autopct="%1.1f%%",
    startangle=90,
    colors=["skyblue", "orange", "lightgreen"],
)
ax2.set_title("Taux Annulation 2023")

plt.tight_layout()
plt.savefig("Figure_3C.png")
