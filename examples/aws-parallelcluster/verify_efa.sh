#!/bin/bash
#SBATCH --partition=pigeons
#SBATCH --nodes=2
#SBATCH --ntasks=2
#SBATCH --ntasks-per-node=1
#SBATCH --time=00:05:00
#SBATCH --output=verify-efa-%j.out

set -euo pipefail

echo "MPI executable: $(command -v mpiexec)"
mpiexec --version

# Each allocated node must expose the EFA Libfabric provider.
srun --nodes=2 --ntasks=2 --ntasks-per-node=1 \
  bash -ec 'hostname; fi_info -p efa -t FI_EP_RDM'
