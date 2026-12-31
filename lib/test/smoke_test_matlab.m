% smoke_test_matlab.m — minimal smoke test for the GeometricMedicalPhantoms MATLAB wrapper.
%
% Usage (from lib/test/):
%   matlab -batch "smoke_test_matlab"
%
% Usage with explicit CLI path or bundle root:
%   matlab -batch "smoke_test_matlab('/path/to/geomphantoms')"
%
% Prerequisites:
%   - The geomphantoms CLI executable is installed or built
%   - The executable is on PATH, in app/build/bin, or passed explicitly

function smoke_test_matlab(cli_location)

    if nargin < 1; cli_location = []; end

    % Locate the MATLAB toolbox relative to this file.
    test_dir    = fileparts(mfilename('fullpath'));
    toolbox_dir = fullfile(test_dir, '..', 'matlab', 'toolbox');
    addpath(toolbox_dir);

    failures = {};

    function ok = chk(cond, name, detail)
        if nargin < 3; detail = ''; end
        if cond
            fprintf('[PASS] %s\n', name);
            ok = true;
        else
            if isempty(detail)
                fprintf(2, '[FAIL] %s\n', name);
            else
                fprintf(2, '[FAIL] %s: %s\n', name, detail);
            end
            failures{end+1} = name; %#ok<AGROW>
            ok = false;
        end
    end

    % ----------------------------------------------------------------
    % Construct wrapper
    % ----------------------------------------------------------------
    try
        lib = GeometricMedicalPhantoms(cli_location);
    catch ME
        fprintf(2, '[FAIL] GeometricMedicalPhantoms constructor: %s\n', ME.message);
        error('Constructor failed — cannot continue smoke tests.');
    end

    % ----------------------------------------------------------------
    % Version
    % ----------------------------------------------------------------
    ver = lib.version();
    fprintf('[version] %s\n', ver);
    chk(ischar(ver) && ~isempty(ver), 'version returns non-empty string');

    % ----------------------------------------------------------------
    % Shepp-Logan 3-D
    % ----------------------------------------------------------------
    sl3d = lib.createSheppLoganPhantom3D(16, 16, 16);
    nonzero = nnz(sl3d);
    fprintf('[shepp_logan_3d] %d / %d non-zero voxels\n', nonzero, numel(sl3d));
    chk(isequal(size(sl3d), [16 16 16]), 'shepp_logan_3d shape', ...
        sprintf('got %s', mat2str(size(sl3d))));
    chk(nonzero > 0, 'shepp_logan_3d has non-zero voxels');

    % ----------------------------------------------------------------
    % Shepp-Logan 2-D
    % ----------------------------------------------------------------
    sl2d = lib.createSheppLoganPhantom2D(32, 32, lib.AXIS_AXIAL);
    fprintf('[shepp_logan_2d] first value: %f\n', sl2d(1,1));
    chk(isequal(size(sl2d), [32 32]), 'shepp_logan_2d shape', ...
        sprintf('got %s', mat2str(size(sl2d))));

    % ----------------------------------------------------------------
    % Tubes 3-D
    % ----------------------------------------------------------------
    tg = lib.tubesGeometryDefault();
    ti = lib.tubesIntensitiesDefault();
    tubes3d = lib.createTubesPhantom3D(16, 16, 16, tg, ti);
    nonzero_t = nnz(tubes3d);
    fprintf('[tubes_3d] %d / %d non-zero voxels\n', nonzero_t, numel(tubes3d));
    chk(isequal(size(tubes3d), [16 16 16]), 'tubes_3d shape', ...
        sprintf('got %s', mat2str(size(tubes3d))));
    chk(nonzero_t > 0, 'tubes_3d has non-zero voxels');

    % ----------------------------------------------------------------
    % Respiratory signal
    % ----------------------------------------------------------------
    [t_resp, sig] = lib.generateRespiratorySignal(10.0, 50.0, 15.0);
    sig_min = min(sig);  sig_max = max(sig);
    fprintf('[respiratory] range [%.3f, %.3f] L\n', sig_min, sig_max);
    chk(numel(t_resp) == 500 && numel(sig) == 500, 'respiratory signal length');
    chk(sig_min >= 1.0 && sig_max <= 5.0, 'respiratory signal in expected range [1,5] L', ...
        sprintf('got [%.3f, %.3f]', sig_min, sig_max));

    % ----------------------------------------------------------------
    % Cardiac signals
    % ----------------------------------------------------------------
    [~, lv, rv, la, ra] = lib.generateCardiacSignals(5.0, 200.0, 70.0);
    fprintf('[cardiac] lv(1)=%.1f mL, rv(1)=%.1f mL, la(1)=%.1f mL, ra(1)=%.1f mL\n', ...
            lv(1), rv(1), la(1), ra(1));
    chk(lv(1) >= 10.0 && lv(1) <= 300.0, 'cardiac LV volume in range', ...
        sprintf('lv(1)=%.1f', lv(1)));

    % ----------------------------------------------------------------
    % Static torso 3-D
    % ----------------------------------------------------------------
    tissue = lib.torsoIntensitiesDefault();
    torso  = lib.createTorsoPhantom3D(16, 16, 16, 'intensities', tissue);
    nonzero_tor = nnz(torso);
    fprintf('[torso_3d] %d / %d non-zero voxels (1 frame)\n', nonzero_tor, 16*16*16);
    chk(size(torso, 1) == 16 && size(torso, 2) == 16 && size(torso, 3) == 16, ...
        'torso_3d spatial shape', sprintf('got %s', mat2str(size(torso))));
    chk(nonzero_tor > 0, 'torso_3d has non-zero voxels');

    % ----------------------------------------------------------------
    % Masks
    % ----------------------------------------------------------------
    n = [24 20 16];
    lungs = lib.createTorsoPhantom3D(n(1), n(2), n(3), 'mask', struct('lung', true));
    image = lib.createTorsoPhantom3D(n(1), n(2), n(3));
    chk(islogical(lungs) && any(lungs(:)) && isequal(lungs, image == single(tissue.lung)), 'torso_3d mask');
    lungs = lib.createTorsoPhantom2D(n(1), n(2), lib.AXIS_CORONAL, 0.0, 'mask', struct('lung', true));
    image = lib.createTorsoPhantom2D(n(1), n(2), lib.AXIS_CORONAL, 0.0);
    chk(islogical(lungs) && any(lungs(:)) && isequal(lungs, image == single(tissue.lung)), 'torso_2d mask');

    ti.tube_fillings = [0.5 0.75 1.0];
    mask = struct('tube_fillings', [false true false]);
    tube = lib.createTubesPhantom3D(n(1), n(2), n(3), [], [], mask);
    image = lib.createTubesPhantom3D(n(1), n(2), n(3), [], ti);
    chk(islogical(tube) && any(tube(:)) && isequal(tube, image == single(0.75)), 'tubes_3d mask');
    tube = lib.createTubesPhantom2D(n(1), n(2), lib.AXIS_AXIAL, 0.0, [], [], mask);
    image = lib.createTubesPhantom2D(n(1), n(2), lib.AXIS_AXIAL, 0.0, [], ti);
    chk(islogical(tube) && any(tube(:)) && isequal(tube, image == single(0.75)), 'tubes_2d mask');
    tube = lib.createTubesPhantom2D(n(1), n(2), lib.AXIS_AXIAL, 0.0, [], [], struct('tube_fillings', true));
    chk(islogical(tube) && any(tube(:)), 'mask of a single tube');

    skull = lib.createSheppLoganPhantom3D(n(1), n(2), n(3), [], struct('skull', true));
    image = lib.createSheppLoganPhantom3D(n(1), n(2), n(3));
    chk(islogical(skull) && any(skull(:)) && isequal(skull, image == 2), 'shepp_logan_3d mask');
    skull = lib.createSheppLoganPhantom2D(n(1), n(2), lib.AXIS_AXIAL, 0.0, [], struct('skull', true));
    image = lib.createSheppLoganPhantom2D(n(1), n(2), lib.AXIS_AXIAL, 0.0);
    chk(islogical(skull) && any(skull(:)) && isequal(skull, image == 2), 'shepp_logan_2d mask');

    % ----------------------------------------------------------------
    % Structs with some of the fields
    % ----------------------------------------------------------------
    changed = tissue;
    changed.lung = 0.3;
    chk(isequal(lib.createTorsoPhantom2D(32, 32, [], [], 'intensities', struct('lung', 0.3)), ...
        lib.createTorsoPhantom2D(32, 32, [], [], 'intensities', changed)), 'intensities with a single field');
    [~, sig] = lib.generateRespiratorySignal(10.0, 50.0, 15.0, struct('min_volume', 2.0));
    chk(min(sig) < 2.1 && max(sig) > 2.9, 'physiology with a single field');

    fillings = struct('outer_cylinder', true, 'tube_fillings', [1 0 0; 0 1 0]);
    converted = struct('outer_cylinder', 1, 'tube_fillings', [1 0 0 1 0 0]);
    chk(isequal(lib.createTubesPhantom3D(16, 16, 8, [], fillings), lib.createTubesPhantom3D(16, 16, 8, [], converted)), ...
        'logical values and a matrix of fillings');

    % ----------------------------------------------------------------
    % Errors
    % ----------------------------------------------------------------
    function rejects(call, message, name)
        try
            call();
            chk(false, [name, ' is rejected']);
        catch ME
            chk(contains(ME.message, message), [name, ' is rejected'], ME.message);
        end
    end
    misspelled = tissue;
    misspelled.lungs = 0.3;
    rejects(@() lib.createTorsoPhantom2D(16, 16, [], [], 'intensities', tissue, 'mask', struct('lung', true)), ...
        'cannot be combined', 'a mask together with intensities');
    rejects(@() lib.createTorsoPhantom2D(16, 16, [], [], 'intensities', misspelled), 'Unknown field ''lungs''', 'an unknown field');
    rejects(@() lib.createTorsoPhantom2D(16.6, 16), 'whole numbers', 'a fractional size');
    rejects(@() GeometricMedicalPhantoms('/nonexistent/geomphantoms'), 'No geomphantoms CLI executable', 'a wrong path of the CLI');

    % ----------------------------------------------------------------
    % Result
    % ----------------------------------------------------------------
    if isempty(failures)
        fprintf('\n=== All MATLAB smoke tests passed ===\n');
    else
        fprintf(2, '\n=== %d smoke test(s) FAILED ===\n', numel(failures));
        error('GeometricMedicalPhantoms:smokeTestFailed', ...
              '%d smoke test(s) failed', numel(failures));
    end
end
