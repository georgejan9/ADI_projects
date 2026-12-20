//=====================================================================
// fft_stimulus.sv
//
// Stimulus generator: reads the MATLAB-generated test vector file
// (sdf_fft16_fixed_io.txt) and produces one fft_transaction per
// seed (frame).
//
// File format (tab/space separated):
//   seed  k  x_real  x_imag  yFixed_real  yFixed_imag
//
// Each seed contains N=16 consecutive rows (k = 0 … 15).
class fft_stimulus;

    // ---- Parsed stimulus storage ----
    fft_transaction frames [$];     // queue of all loaded frames
    int             num_frames;

    // ----------------------------------------------------------------
    // load()  — parse the text file and fill the frames queue
    // ----------------------------------------------------------------
    function void load(string filename);
        int    fd;
        string line_str;
        int    seed_val, k_val;
        real   xr, xi, yr, yi;
        int    cur_seed;
        fft_transaction tr;

        fd = $fopen(filename, "r");
        if (fd == 0) begin
            $fatal(1, "[STIMULUS] Cannot open file: %s", filename);
        end

        // Skip the header line
        void'($fgets(line_str, fd));

        cur_seed = -1;
        tr = null;

        while (!$feof(fd)) begin
            if ($fscanf(fd, "%d %d %e %e %e %e",
                        seed_val, k_val, xr, xi, yr, yi) == 6) begin

                // New frame starts at k = 0
                if (k_val == 0) begin
                    if (tr != null)
                        frames.push_back(tr);
                    tr = new();
                    tr.seed_id = seed_val;
                    cur_seed   = seed_val;
                end

                tr.x_re[k_val] = xr;
                tr.x_im[k_val] = xi;
                tr.y_re[k_val] = yr;
                tr.y_im[k_val] = yi;
            end
        end

        // Push the last frame
        if (tr != null)
            frames.push_back(tr);

        $fclose(fd);
        num_frames = frames.size();
        $display("[STIMULUS] Loaded %0d frames from %s", num_frames, filename);
    endfunction

endclass
