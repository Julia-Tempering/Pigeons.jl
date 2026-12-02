using Pigeons
using Serialization: serialize
using Test

@testset "AWS ParallelCluster preset" begin
    settings_without_partition = Pigeons._aws_parallelcluster_mpi_settings(
        library_name = "/opt/amazon/openmpi/lib/libmpi")
    @test isempty(settings_without_partition.add_to_submission)

    settings = Pigeons._aws_parallelcluster_mpi_settings(
        partition = "pigeons",
        add_to_submission = ["#SBATCH --exclusive"],
        library_name = "/opt/amazon/openmpi/lib/libmpi")

    @test settings.submission_system == :slurm
    @test settings.environment_modules == String[]
    @test settings.library_name == "/opt/amazon/openmpi/lib/libmpi"
    @test settings.add_to_submission == [
        "#SBATCH --partition=pigeons",
        "#SBATCH --exclusive"]

    mktempdir() do exec_folder
        submission = MPIProcesses(
            n_mpi_processes = 2,
            n_threads = 1,
            memory = "1gb",
            add_to_submission = [
                "#SBATCH --nodes=2",
                "#SBATCH --ntasks-per-node=1"])
        script_path = Pigeons.mpi_submission_script(
            exec_folder,
            submission,
            `julia smoke_test.jl`,
            settings)
        script = read(script_path, String)

        @test isdir(joinpath(exec_folder, "info"))
        @test contains(script, "#SBATCH --partition=pigeons")
        @test contains(script, "#SBATCH --exclusive")
        @test contains(script, "#SBATCH --nodes=2")
        @test contains(script, "#SBATCH --ntasks-per-node=1")
        @test contains(script, "#SBATCH --ntasks=2")
        @test contains(script, "#SBATCH --mem-per-cpu=1gb")
        @test contains(script, "mpiexec --output-filename")
    end
end

@testset "MPI library discovery" begin
    mktempdir() do prefix
        bin_dir = mkpath(joinpath(prefix, "bin"))
        chmod(touch(joinpath(bin_dir, "mpiexec")), 0o755)
        lib_dir = mkpath(joinpath(prefix, "lib64"))
        touch(joinpath(lib_dir, "libmpi.so"))

        withenv("PATH" => bin_dir) do
            @test Pigeons.find_libmpi_from_mpiexec() == joinpath(lib_dir, "libmpi")
        end
    end
end

@testset "MPI setup preserves settings on discovery failure" begin
    mktempdir() do home_dir
        withenv("HOME" => home_dir) do
            folder = mkpath(Pigeons.mpi_settings_folder())
            settings = Pigeons.MPISettings(submission_system = :slurm)
            serialize(joinpath(folder, "settings.jls"), settings)
            write(joinpath(folder, "modules.sh"), "module load existing")
            touch(joinpath(folder, "complete"))

            invalid_settings = Pigeons.MPISettings(
                submission_system = :slurm,
                add_to_submission = ["#SBATCH --partition=other"],
                library_name = joinpath(home_dir, "missing-libmpi"))
            @test_throws ErrorException Pigeons.setup_mpi(invalid_settings)
            @test isempty(Pigeons.load_mpi_settings().add_to_submission)
            @test read(joinpath(folder, "modules.sh"), String) == "module load existing"
        end
    end
end
