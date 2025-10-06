#!/bin/bash

cd ../OUT/

for dir in ./*/; do
	echo $dir
	for files in $dir/*.csv; do
		echo $files
		sed -i 's/;/,/g' $files
	done
done
