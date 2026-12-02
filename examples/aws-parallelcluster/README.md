# Pigeons on AWS ParallelCluster

This example creates a reusable Slurm cluster with an inexpensive head node and
EFA-enabled compute nodes that scale from zero to two. It is deliberately small:
validate it first, then raise `MaxCount` and the AWS HPC instance quota.

## Prerequisites

- AWS ParallelCluster 3.15 or later and the AWS CLI
- an EC2 key pair
- a VPC with a public subnet for the head node and a private subnet with outbound
  internet access for compute nodes
- an On-Demand HPC instance quota of at least 192 vCPUs for the two-node test

AWS ParallelCluster's current EFA network layout gives compute nodes multiple
network interfaces. Those nodes cannot receive automatically assigned public IPs,
which is why the template uses a private subnet. A NAT gateway is the simplest
way to provide outbound access while validating the setup.

## Create the cluster

1. Copy `cluster-config.yaml` and replace the three bracketed values.
2. Validate and create it:

   ```sh
   pcluster create-cluster --cluster-name pigeons --cluster-configuration cluster-config.yaml --dryrun true
   pcluster create-cluster --cluster-name pigeons --cluster-configuration cluster-config.yaml
   pcluster describe-cluster --cluster-name pigeons --region us-east-2
   ```

3. Connect to the head node:

   ```sh
   pcluster ssh --cluster-name pigeons --region us-east-2 -i /path/to/key.pem
   ```

The template uses EFS for the shared home directory. Julia, packages, project
files, checkpoints, and results placed under `/home` are therefore visible from
the head and compute nodes. EFS also avoids making the small head node serve all
worker filesystem traffic.

## Install Julia and configure Pigeons

Install a supported Julia release under the shared home directory. Put this
Pigeons checkout on that shared filesystem too. In your Julia project, run
`using Pkg; Pkg.develop(path = "/path/to/Pigeons.jl")` to use the same checkout
as these examples. AWS ParallelCluster places its EFA-enabled Open MPI on
`PATH` by default. Confirm this before configuring Pigeons:

```sh
which mpiexec
mpiexec --version
```

Then run this once from Julia on the head node:

```julia
using Pigeons
Pigeons.setup_mpi_aws_parallelcluster(partition = "pigeons")
```

The preset records the Slurm and MPI settings in `~/.pigeons`. It does not create
or change AWS resources. If MPI discovery fails, setup stops with the underlying
error instead of recording a completed configuration.

## Validate two-node communication

From this directory on the head node, first check that both workers expose EFA:

```sh
sbatch --wait verify_efa.sh
```

After that job succeeds, submit the Pigeons smoke test:

```sh
julia --project=/path/to/your/project -i smoke_test.jl
```

The smoke test requests exactly one MPI process on each of two nodes and uses
Pigeons' serial correctness check. Record the time spent waiting for Slurm to
provision nodes separately from the job runtime when measuring cold-start cost.
The `-i` flag keeps Julia open so you can
inspect it with `watch(result)` and load its checkpoint with
`Pigeons.load(result)`.

## Scale up

Increase `MaxCount` only after the smoke test passes. For normal runs, omit the
smoke test's `--nodes` and `--ntasks-per-node` directives and let Slurm pack the
requested MPI processes across the available cores. Set `memory` according to the
worker's memory per core; Pigeons' general default of `8gb` is too large for the
4 GiB/core `hpc6a.48xlarge` example.

Compute nodes shut down after five idle minutes. The head node, EFS storage, NAT
gateway, and related networking remain billable until they are deleted. Preserve
results outside the cluster before deleting resources whose deletion policies do
not retain data. To remove this cluster after backing up your results, run
`pcluster delete-cluster --cluster-name pigeons --region us-east-2`. A NAT
gateway you provisioned separately stays in place until you remove it.
