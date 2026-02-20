mdtk -i init/init.inpcrd -p init/init.prmtop -c 01_em.toml -o 01_opt -r init/init.inpcrd --platform opencl
mdtk -i 01_opt/em.xml -p init/init.prmtop -c 02_nvt.toml -o 02_nvt-150/ -r 01_opt/em.xml --platform opencl
mdtk -i 02_nvt-150/nvt-150.xml -p init/init.prmtop -c 03_npt.toml -o 03_npt-300/ -r 02_nvt-150/nvt-150.xml --platform opencl
mdtk -i 03_npt-300/npt-300.xml -p init/init.prmtop -c 04_prod.toml -o 04_npt-prod/ --platform opencl
