module ALU # (
	parameter size = 16 
)(
	input 	wire	signed [size-1:0]	A,B,
	input	wire 	[1:0]		sel,
	input	wire 				clk,rst,
	output 	reg		signed [size:0]	OUT,
	output 	reg					Arith,Logic
);
reg Arith_comb,Logic_comb;
reg signed [size:0] OUT_comb;

always @ (*)
	begin
		case (sel)
			2'b00:begin
				OUT_comb = A+B ;
				{Arith_comb,Logic_comb} = 2'b10;
			end	
			2'b01:begin
				OUT_comb = A-B ;
				{Arith_comb,Logic_comb} = 2'b10;
			end
			2'b10:begin
				OUT_comb = {1'b0,A&B} ;
				{Arith_comb,Logic_comb} = 2'b01;
			end
			2'b11:begin
				OUT_comb = {1'b0,A|B} ;
				{Arith_comb,Logic_comb} = 2'b01;
			end
			default :begin
				OUT_comb = 'b0 ;
				{Arith_comb,Logic_comb} = 2'b00;
			end
		endcase
	end
always @(posedge clk or negedge rst)
	begin
		if (!rst)
			begin
				OUT <= 'b0;
				Arith <= 'b0;
				Logic <= 'b0;
			end
		else 
			begin
				OUT <= OUT_comb;
				Arith <= Arith_comb;
				Logic <= Logic_comb;			
			end
	end
endmodule 