import os
import pandas as pd
from reportlab.lib import colors
from reportlab.lib.pagesizes import A4
from reportlab.platypus import (
    SimpleDocTemplate,
    Table,
    TableStyle,
    Spacer,
    Paragraph,
    PageBreak,
    Image,
)
from reportlab.lib.styles import getSampleStyleSheet


file_paths_dict = {
    "entry_1": {
        "csv_file_path": "../OUT/1/Nombre Affaire Global par District aff.csv",
        "figure_path": "../REPORT_DATA/GRAPHS/Figure_1.png",
        "name": "Nombre Affaire Global par District",
    },
    "entry_2": {
        "csv_file_path": "../OUT/9/Delai Traitement Global par Region days.csv",
        "figure_path": "../REPORT_DATA/GRAPHS/Figure_2.png",
        "name": "Delai Traitement Global",
    },
    "entry_3": {
        "csv_file_path": "../OUT/3/ Taux Annulation Global par Region perc.csv",
        "figure_path": "../REPORT_DATA/GRAPHS/Figure_3.png",
        "name": "Taux d'annulation global",
    },
    "entry_4": {
        "csv_file_path": "../OUT/5/Delai Paiement Global par District days.csv",
        "figure_path": "../REPORT_DATA/GRAPHS/Figure_4.png",
        "name": "Delai Paiement Global",
    },
    "entry_5": {
        "csv_file_path": "../OUT/1C/Nombre Affaire par District aff.csv",
        "figure_path": "../REPORT_DATA/COMPARAISON_GRAPHS/Figure_1C.png",
        "name": "Comparaison des affaires totales par district pour 2022 et 2023",
    },
    "entry_6": {
        "csv_file_path": "../OUT/9C/Delai Traitement Global par Region days.csv",
        "figure_path": "../REPORT_DATA/COMPARAISON_GRAPHS/Figure_2C.png",
        "name": "Comparaison des délais de traitement par district pour 2022 et 2023",
    },
    "entry_7": {
        "csv_file_path": "../OUT/Taux Annulation Global par Region perc.csv",
        "figure_path": "../REPORT_DATA/COMPARAISON_GRAPHS/Figure_3C.png",
        "name": "Taux Annulation 2022 / Taux Annulation 2023 ",
    },
    "entry_8": {
        "csv_file_path": "../OUT/5C/Delai Paiement Global par District days.csv",
        "figure_path": "../REPORT_DATA/COMPARAISON_GRAPHS/Figure_4C.png",
        "name": "Comparaison des délais de paiement par district pour 2022 et 2023",
    },
}


def dataframe_to_table(df):
    data = [df.columns.to_list()] + df.values.tolist()
    table = Table(data)
    style = TableStyle(
        [
            ("BACKGROUND", (0, 0), (-1, 0), colors.HexColor("#ace1af")),
            ("TEXTCOLOR", (0, 0), (-1, 0), colors.whitesmoke),
            ("ALIGN", (0, 0), (-1, -1), "CENTER"),
            ("FONTNAME", (0, 0), (-1, 0), "Helvetica-Bold"),
            ("FONTSIZE", (0, 0), (-1, 0), 12),
            ("BOTTOMPADDING", (0, 0), (-1, 0), 12),
            ("BACKGROUND", (0, 1), (-1, -1), colors.transparent),
            ("GRID", (0, 0), (-1, -1), 1, colors.black),
        ]
    )
    table.setStyle(style)
    return table


def read_csv_file(filepath):
    try:
        return pd.read_csv(filepath, encoding="utf-8")
    except UnicodeDecodeError:
        return pd.read_csv(filepath, encoding="ISO-8859-1")


def generate_pdf_report(file_paths_dict, output_filename):
    pdf = SimpleDocTemplate(output_filename, pagesize=A4)
    elements = []

    styles = getSampleStyleSheet()
    styles["Normal"].fontName = "Helvetica"
    styles["Normal"].alignment = 1
    styles["Normal"].fontSize = 12
    styles["Normal"].leading = 15
    styles["Normal"].spaceAfter = 12
    styles["Normal"].textColor = colors.black

    page_height = A4[1]
    elements.append(Spacer(1, page_height / 4))
    elements.append(Paragraph("Rapport Sur la Gestion des Banchement", styles["Title"]))
    elements.append(
        Paragraph("Projet : Rapport d'analyse des données", styles["Normal"])
    )
    elements.append(Paragraph("Date: 22/09/2024", styles["Normal"]))
    elements.append(PageBreak())

    for entry_name, paths in file_paths_dict.items():
        csv_file_path = paths["csv_file_path"]
        figure_file_path = paths["figure_path"]

        df = read_csv_file(csv_file_path)
        elements.append(Paragraph(f"Data for {paths['name']}", styles["Heading2"]))
        table = dataframe_to_table(df)
        elements.append(table)

        if os.path.exists(figure_file_path):
            elements.append(Spacer(1, 30))
            elements.append(
                Paragraph(
                    f"Figure pour {paths['name']}",
                    styles["Heading2"],
                )
            )
            elements.append(Spacer(1, 30))
            elements.append(Image(figure_file_path, width=400, height=200))
        else:
            elements.append(
                Paragraph(f"Figure pas trouvé {paths['name']}", styles["Normal"])
            )

        elements.append(PageBreak())

    pdf.build(elements)


def main():
    generate_pdf_report(file_paths_dict, "/tmp/report.pdf")


if __name__ == "__main__":
    main()
