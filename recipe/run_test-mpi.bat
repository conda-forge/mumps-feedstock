@echo on
:: Windows mumps-mpi test (Intel MPI, ifx ABI), everything on 2 ranks.
:: 1. test_mpi_orderings: PORD, METIS, SCOTCH and PT-SCOTCH on a 3D problem.
:: 2. test_mpi_i8: Fortran consumer compiled like code_aster
::    (/integer-size:64 /real-size:64 /names:lowercase /assume:underscore).
:: 3. The bundled Fortran simpletests (default integers) and the C example.
setlocal

set "LIB=%PREFIX%\Library\lib;%LIB%"
set "INCLUDE=%PREFIX%\opt\compiler\include\intel64;%PREFIX%\Library\include;%INCLUDE%"
set "PATH=%PREFIX%\Library\bin\compiler;%PREFIX%\Library\bin;%PATH%"
set "INC=/I%PREFIX%\Library\include"
set "FLAGS=/nologo /fpp /MD /names:lowercase /assume:underscore"
set "LINK_ARGS=/link /LIBPATH:%PREFIX%\Library\lib"

ifx %FLAGS% %INC% test_mpi_orderings.F90 /exe:test_mpi_orderings.exe %LINK_ARGS% dmumps.lib impi.lib
if errorlevel 1 exit 1
mpiexec -n 2 test_mpi_orderings.exe
if %ERRORLEVEL% neq 0 exit 1

ifx %FLAGS% /integer-size:64 /real-size:64 %INC% test_mpi_i8.F90 /exe:test_mpi_i8.exe %LINK_ARGS% dmumps.lib impi.lib
if errorlevel 1 exit 1
mpiexec -n 2 test_mpi_i8.exe
if %ERRORLEVEL% neq 0 exit 1

cd examples
for %%p in (s d c z) do (
    ifx %FLAGS% %INC% %%psimpletest.F /exe:%%psimpletest.exe %LINK_ARGS% %%pmumps.lib impi.lib
    if errorlevel 1 exit 1
)
%CC% /nologo /MD %INC% c_example.c /Fe:c_example.exe %LINK_ARGS% dmumps.lib impi.lib
if errorlevel 1 exit 1

mpiexec -n 2 ssimpletest.exe < input_simpletest_real
if %ERRORLEVEL% neq 0 exit 1
mpiexec -n 2 dsimpletest.exe < input_simpletest_real
if %ERRORLEVEL% neq 0 exit 1
mpiexec -n 2 csimpletest.exe < input_simpletest_cmplx
if %ERRORLEVEL% neq 0 exit 1
mpiexec -n 2 zsimpletest.exe < input_simpletest_cmplx
if %ERRORLEVEL% neq 0 exit 1
mpiexec -n 2 c_example.exe
if %ERRORLEVEL% neq 0 exit 1
