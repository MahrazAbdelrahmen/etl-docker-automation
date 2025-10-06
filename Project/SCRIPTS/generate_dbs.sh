#!/bin/bash

regions=(
	"1 A 3221"
	"2 B 5000"
	"3 C 1200"
)

for region in "${regions[@]}"; do
	set -- $region
	region_number=$1
	region_name=$2
	region_code=$3
	echo "GENERATION BD POUR $region"
	echo '----------------------------------------------'
	./db_script.sh "$region_number" "$region_name" "$region_code"

	echo "Script exécutée pour: $region_number - $region_name ($region_code)" >>run_history.log
done
