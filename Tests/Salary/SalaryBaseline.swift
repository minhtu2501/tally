import Foundation

/// Every line of the salary regression and review sets, and every prefix of each as it is typed, as `main` showed
/// them before salary phrases (918dd08): locale, line and signature, separated by tabs.
enum SalaryBaseline {
    static let tsv = """
        vi_VN	l	error: Unknown variable l | identifier@0+1
        vi_VN	lư	error: Unknown variable lư | identifier@0+2
        vi_VN	lươ	error: Unknown variable lươ | identifier@0+3
        vi_VN	lươn	error: Unknown variable lươn | identifier@0+4
        vi_VN	lương	error: Unknown variable lương | identifier@0+5
        vi_VN	lương g	text | 
        vi_VN	lương gr	text | 
        vi_VN	lương gro	text | 
        vi_VN	lương gros	text | 
        vi_VN	lương gross	text | 
        vi_VN	lương gross (	text | 
        vi_VN	lương gross (l	text | 
        vi_VN	lương gross (lư	text | 
        vi_VN	lương gross (lươ	text | 
        vi_VN	lương gross (lươn	text | 
        vi_VN	lương gross (lương	text | 
        vi_VN	lương gross (lương g	text | 
        vi_VN	lương gross (lương gr	text | 
        vi_VN	lương gross (lương gro	text | 
        vi_VN	lương gross (lương gros	text | 
        vi_VN	lương gross (lương gross	text | 
        vi_VN	lương gross (lương gross 3	text | 
        vi_VN	lương gross (lương gross 30	text | 
        vi_VN	lương gross (lương gross 30t	text | 
        vi_VN	lương gross (lương gross 30tr	text | 
        vi_VN	lương gross (lương gross 30tr v	text | 
        vi_VN	lương gross (lương gross 30tr vù	text | 
        vi_VN	lương gross (lương gross 30tr vùn	text | 
        vi_VN	lương gross (lương gross 30tr vùng	text | 
        vi_VN	lương gross (lương gross 30tr vùng 5	text | 
        vi_VN	lương gross (lương gross 30tr vùng 5)	text | 
        vi_VN	lương gross (lương gross 30tr vùng 5) g	text | 
        vi_VN	lương gross (lương gross 30tr vùng 5) gh	text | 
        vi_VN	lương gross (lương gross 30tr vùng 5) ghi	text | 
        vi_VN	lương gross (lương gross 30tr vùng 5) ghi c	text | 
        vi_VN	lương gross (lương gross 30tr vùng 5) ghi ch	text | 
        vi_VN	lương gross (lương gross 30tr vùng 5) ghi chú	text | 
        vi_VN	lương gross (lương gross 30tr vùng 5 g	text | 
        vi_VN	lương gross (lương gross 30tr vùng 5 gh	text | 
        vi_VN	lương gross (lương gross 30tr vùng 5 ghi	text | 
        vi_VN	lương gross (lương gross 30tr vùng 5 ghi c	text | 
        vi_VN	lương gross (lương gross 30tr vùng 5 ghi ch	text | 
        vi_VN	lương gross (lương gross 30tr vùng 5 ghi chú	text | 
        vi_VN	lương n	text | 
        vi_VN	lương ne	text | 
        vi_VN	lương net	text | 
        vi_VN	lương net (	text | 
        vi_VN	lương net (l	text | 
        vi_VN	lương net (lư	text | 
        vi_VN	lương net (lươ	text | 
        vi_VN	lương net (lươn	text | 
        vi_VN	lương net (lương	text | 
        vi_VN	lương net (lương g	text | 
        vi_VN	lương net (lương gr	text | 
        vi_VN	lương net (lương gro	text | 
        vi_VN	lương net (lương gros	text | 
        vi_VN	lương net (lương gross	text | 
        vi_VN	lương net (lương gross 3	text | 
        vi_VN	lương net (lương gross 30	text | 
        vi_VN	lương net (lương gross 30t	text | 
        vi_VN	lương net (lương gross 30tr	text | 
        vi_VN	lương net (lương gross 30tr 1	text | 
        vi_VN	lương net (lương gross 30tr 1,	text | 
        vi_VN	lương net (lương gross 30tr 1,5	text | 
        vi_VN	lương net (lương gross 30tr 1,5 p	text | 
        vi_VN	lương net (lương gross 30tr 1,5 ph	text | 
        vi_VN	lương net (lương gross 30tr 1,5 phụ	text | 
        vi_VN	lương net (lương gross 30tr 1,5 phụ t	text | 
        vi_VN	lương net (lương gross 30tr 1,5 phụ th	text | 
        vi_VN	lương net (lương gross 30tr 1,5 phụ thu	text | 
        vi_VN	lương net (lương gross 30tr 1,5 phụ thuộ	text | 
        vi_VN	lương net (lương gross 30tr 1,5 phụ thuộc	text | 
        vi_VN	lương gross (lu	text | 
        vi_VN	lương gross (luo	text | 
        vi_VN	lương gross (luon	text | 
        vi_VN	lương gross (luong	text | 
        vi_VN	lương gross (luong n	text | 
        vi_VN	lương gross (luong ne	text | 
        vi_VN	lương gross (luong net	text | 
        vi_VN	lương gross (luong net 3	text | 
        vi_VN	lương gross (luong net 30	text | 
        vi_VN	lương gross (luong net 30t	text | 
        vi_VN	lương gross (luong net 30tr	text | 
        vi_VN	lương gross (luong net 30tr v	text | 
        vi_VN	lương gross (luong net 30tr vù	text | 
        vi_VN	lương gross (luong net 30tr vùn	text | 
        vi_VN	lương gross (luong net 30tr vùng	text | 
        vi_VN	lương gross (luong net 30tr vùng 9	text | 
        vi_VN	lương gross (lương gross 30tr vùng 5) v	text | 
        vi_VN	lương gross (lương gross 30tr vùng 5) vù	text | 
        vi_VN	lương gross (lương gross 30tr vùng 5) vùn	text | 
        vi_VN	lương gross (lương gross 30tr vùng 5) vùng	text | 
        vi_VN	v	error: Unknown variable v | identifier@0+1
        vi_VN	va	error: Unknown variable va | identifier@0+2
        vi_VN	vay	error: Unknown variable vay | identifier@0+3
        vi_VN	vay (	text | 
        vi_VN	vay (l	text | 
        vi_VN	vay (lư	text | 
        vi_VN	vay (lươ	text | 
        vi_VN	vay (lươn	text | 
        vi_VN	vay (lương	text | 
        vi_VN	vay (lương g	text | 
        vi_VN	vay (lương gr	text | 
        vi_VN	vay (lương gro	text | 
        vi_VN	vay (lương gros	text | 
        vi_VN	vay (lương gross	text | 
        vi_VN	vay (lương gross 3	text | 
        vi_VN	vay (lương gross 30	text | 
        vi_VN	vay (lương gross 30t	text | 
        vi_VN	vay (lương gross 30tr	text | 
        vi_VN	vay (lương gross 30tr v	text | 
        vi_VN	vay (lương gross 30tr vù	text | 
        vi_VN	vay (lương gross 30tr vùn	text | 
        vi_VN	vay (lương gross 30tr vùng	text | 
        vi_VN	vay (lương gross 30tr vùng 5	text | 
        vi_VN	G	error: Unknown variable G | identifier@0+1
        vi_VN	Gh	error: Unknown variable Gh | identifier@0+2
        vi_VN	Ghi	error: Unknown variable Ghi | identifier@0+3
        vi_VN	Ghi c	text | 
        vi_VN	Ghi ch	text | 
        vi_VN	Ghi chú	text | 
        vi_VN	Ghi chú (	text | 
        vi_VN	Ghi chú (l	text | 
        vi_VN	Ghi chú (lư	text | 
        vi_VN	Ghi chú (lươ	text | 
        vi_VN	Ghi chú (lươn	text | 
        vi_VN	Ghi chú (lương	text | 
        vi_VN	Ghi chú (lương g	text | 
        vi_VN	Ghi chú (lương gr	text | 
        vi_VN	Ghi chú (lương gro	text | 
        vi_VN	Ghi chú (lương gros	text | 
        vi_VN	Ghi chú (lương gross	text | 
        vi_VN	Ghi chú (lương gross 3	text | 
        vi_VN	Ghi chú (lương gross 30	text | 
        vi_VN	Ghi chú (lương gross 30t	text | 
        vi_VN	Ghi chú (lương gross 30tr	text | 
        vi_VN	Ghi chú (lương gross 30tr v	text | 
        vi_VN	Ghi chú (lương gross 30tr vù	text | 
        vi_VN	Ghi chú (lương gross 30tr vùn	text | 
        vi_VN	Ghi chú (lương gross 30tr vùng	text | 
        vi_VN	Ghi chú (lương gross 30tr vùng 5	text | 
        vi_VN	lương gross -	text | 
        vi_VN	lương gross -1	text | 
        vi_VN	lương gross -1t	text | 
        vi_VN	lương gross -1tr	text | 
        vi_VN	lương gross 3	text | 
        vi_VN	lương gross 30	text | 
        vi_VN	lương gross 30t	text | 
        vi_VN	lương gross 30tr	text | 
        vi_VN	lương gross 30tr v	text | 
        vi_VN	lương gross 30tr vù	text | 
        vi_VN	lương gross 30tr vùn	text | 
        vi_VN	lương gross 30tr vùng	text | 
        vi_VN	lương gross 30tr vùng -	text | 
        vi_VN	lương gross 30tr vùng -1	text | 
        vi_VN	lương gross 30tr vùng V	text | 
        vi_VN	lương gross 30tr -	text | 
        vi_VN	lương gross 30tr -1	text | 
        vi_VN	lương gross 30tr -1 p	text | 
        vi_VN	lương gross 30tr -1 ph	text | 
        vi_VN	lương gross 30tr -1 phụ	text | 
        vi_VN	lương gross 30tr -1 phụ t	text | 
        vi_VN	lương gross 30tr -1 phụ th	text | 
        vi_VN	lương gross 30tr -1 phụ thu	text | 
        vi_VN	lương gross 30tr -1 phụ thuộ	text | 
        vi_VN	lương gross 30tr -1 phụ thuộc	text | 
        vi_VN	lương gross 30tr vùng 2	text | 
        vi_VN	lương gross 30tr vùng 2 1	text | 
        vi_VN	lương gross 30tr vùng 2 1 p	text | 
        vi_VN	lương gross 30tr vùng 2 1 ph	text | 
        vi_VN	lương gross 30tr vùng 2 1 phụ	text | 
        vi_VN	lương gross 30tr vùng 2 1 phụ t	text | 
        vi_VN	lương gross 30tr vùng 2 1 phụ th	text | 
        vi_VN	lương gross 30tr vùng 2 1 phụ thu	text | 
        vi_VN	lương gross 30tr vùng 2 1 phụ thuộ	text | 
        vi_VN	lương gross 30tr vùng 2 1 phụ thuộc	text | 
        vi_VN	L	error: Unknown variable L | identifier@0+1
        vi_VN	Lư	error: Unknown variable Lư | identifier@0+2
        vi_VN	Lươ	error: Unknown variable Lươ | identifier@0+3
        vi_VN	Lươn	error: Unknown variable Lươn | identifier@0+4
        vi_VN	Lương	error: Unknown variable Lương | identifier@0+5
        vi_VN	Lương:	text | 
        vi_VN	Lương: 3	3 | comment@0+5 comment@5+1 number@7+1
        vi_VN	Lương: 30	30 | comment@0+5 comment@5+1 number@7+2
        vi_VN	Lương: 30t	30 t | comment@0+5 comment@5+1 number@7+2 unit@9+1
        vi_VN	Lương: 30tr	30.000.000 | comment@0+5 comment@5+1 number@7+2 number@9+2
        vi_VN	Lương t	text | 
        vi_VN	Lương th	text | 
        vi_VN	Lương thá	text | 
        vi_VN	Lương thán	text | 
        vi_VN	Lương tháng	text | 
        vi_VN	Lương tháng 1	text | 
        vi_VN	Lương tháng 12	text | 
        vi_VN	Lương tháng 12 #	text | comment@15+1
        vi_VN	Lương tháng 12 #a	12 | comment@0+5 comment@6+5 number@12+2 tag@15+2
        vi_VN	Lương tháng 12 #an	12 | comment@0+5 comment@6+5 number@12+2 tag@15+3
        vi_VN	n	error: Unknown variable n | identifier@0+1
        vi_VN	ne	error: Unknown variable ne | identifier@0+2
        vi_VN	net	error: Unknown variable net | identifier@0+3
        vi_VN	net 5	error: Unexpected token after the expression. | identifier@0+3 number@4+1
        vi_VN	net 5t	error: Unexpected token after the expression. | identifier@0+3 number@4+1 identifier@5+1
        vi_VN	net 5tr	error: Unexpected token after the expression. | identifier@0+3 number@4+1 identifier@5+2
        vi_VN	Lương 3	text | 
        vi_VN	Lương 30	text | 
        vi_VN	Lương 30t	text | 
        vi_VN	Lương 30tr	text | 
        vi_VN	lương 3	text | 
        vi_VN	lương 30	text | 
        vi_VN	lương 30t	text | 
        vi_VN	lương 30tr	text | 
        vi_VN	Lương tháng 12:	text | 
        vi_VN	Lương tháng 12: 3	3 | comment@0+5 comment@6+5 comment@12+2 comment@14+1 number@16+1
        vi_VN	Lương tháng 12: 30	30 | comment@0+5 comment@6+5 comment@12+2 comment@14+1 number@16+2
        vi_VN	Lương tháng 12: 30t	30 t | comment@0+5 comment@6+5 comment@12+2 comment@14+1 number@16+2 unit@18+1
        vi_VN	Lương tháng 12: 30tr	30.000.000 | comment@0+5 comment@6+5 comment@12+2 comment@14+1 number@16+2 number@18+2
        vi_VN	Lương g	text | 
        vi_VN	Lương gr	text | 
        vi_VN	Lương gro	text | 
        vi_VN	Lương gros	text | 
        vi_VN	Lương gross	text | 
        vi_VN	Lương n	text | 
        vi_VN	Lương ne	text | 
        vi_VN	Lương net	text | 
        vi_VN	lương gross l	text | 
        vi_VN	lương gross là	text | 
        vi_VN	lương gross là g	text | 
        vi_VN	lương gross là gì	text | 
        vi_VN	Lương net:	text | 
        vi_VN	Lương net: 2	2 | comment@0+5 comment@6+3 comment@9+1 number@11+1
        vi_VN	Lương net: 25	25 | comment@0+5 comment@6+3 comment@9+1 number@11+2
        vi_VN	Lương net: 25t	25 t | comment@0+5 comment@6+3 comment@9+1 number@11+2 unit@13+1
        vi_VN	Lương net: 25tr	25.000.000 | comment@0+5 comment@6+3 comment@9+1 number@11+2 number@13+2
        vi_VN	Lương gross:	text | 
        vi_VN	Lương gross: 3	3 | comment@0+5 comment@6+5 comment@11+1 number@13+1
        vi_VN	Lương gross: 30	30 | comment@0+5 comment@6+5 comment@11+1 number@13+2
        vi_VN	Lương gross: 30t	30 t | comment@0+5 comment@6+5 comment@11+1 number@13+2 unit@15+1
        vi_VN	Lương gross: 30tr	30.000.000 | comment@0+5 comment@6+5 comment@11+1 number@13+2 number@15+2
        vi_VN	g	error: Unknown variable g | identifier@0+1
        vi_VN	gr	error: Unknown variable gr | identifier@0+2
        vi_VN	gro	error: Unknown variable gro | identifier@0+3
        vi_VN	gros	error: Unknown variable gros | identifier@0+4
        vi_VN	gross	error: Unknown variable gross | identifier@0+5
        vi_VN	gross 3	error: Unexpected token after the expression. | identifier@0+5 number@6+1
        vi_VN	gross 30	error: Unexpected token after the expression. | identifier@0+5 number@6+2
        vi_VN	gross 30t	error: Unexpected token after the expression. | identifier@0+5 number@6+2 identifier@8+1
        vi_VN	gross 30tr	error: Unexpected token after the expression. | identifier@0+5 number@6+2 identifier@8+2
        vi_VN	net 2	error: Unexpected token after the expression. | identifier@0+3 number@4+1
        vi_VN	net 25	error: Unexpected token after the expression. | identifier@0+3 number@4+2
        vi_VN	net 25t	error: Unexpected token after the expression. | identifier@0+3 number@4+2 identifier@6+1
        vi_VN	net 25tr	error: Unexpected token after the expression. | identifier@0+3 number@4+2 identifier@6+2
        vi_VN	net 25tr 1	error: Unexpected token after the expression. | identifier@0+3 number@4+2 identifier@6+2 number@9+1
        vi_VN	net 25tr 1 p	error: Unexpected token after the expression. | identifier@0+3 number@4+2 identifier@6+2 number@9+1 identifier@11+1
        vi_VN	net 25tr 1 ph	error: Unexpected token after the expression. | identifier@0+3 number@4+2 identifier@6+2 number@9+1 identifier@11+2
        vi_VN	net 25tr 1 phụ	text | 
        vi_VN	net 25tr 1 phụ t	text | 
        vi_VN	net 25tr 1 phụ th	text | 
        vi_VN	net 25tr 1 phụ thu	text | 
        vi_VN	net 25tr 1 phụ thuộ	text | 
        vi_VN	net 25tr 1 phụ thuộc	text | 
        vi_VN	gross 30tr 1	error: Unexpected token after the expression. | identifier@0+5 number@6+2 identifier@8+2 number@11+1
        vi_VN	gross 30tr 1 p	error: Unexpected token after the expression. | identifier@0+5 number@6+2 identifier@8+2 number@11+1 identifier@13+1
        vi_VN	gross 30tr 1 ph	error: Unexpected token after the expression. | identifier@0+5 number@6+2 identifier@8+2 number@11+1 identifier@13+2
        vi_VN	gross 30tr 1 phụ	text | 
        vi_VN	gross 30tr 1 phụ t	text | 
        vi_VN	gross 30tr 1 phụ th	text | 
        vi_VN	gross 30tr 1 phụ thu	text | 
        vi_VN	gross 30tr 1 phụ thuộ	text | 
        vi_VN	gross 30tr 1 phụ thuộc	text | 
        vi_VN	2	2 | number@0+1
        vi_VN	2 n	error: Unknown unit n | number@0+1 unit@2+1
        vi_VN	2 ng	error: Unknown unit ng | number@0+1 unit@2+2
        vi_VN	2 ngư	error: Unknown unit ngư | number@0+1 unit@2+3
        vi_VN	2 ngườ	error: Unknown unit ngườ | number@0+1 unit@2+4
        vi_VN	2 người	error: Unknown unit người | number@0+1 unit@2+5
        vi_VN	2 người p	text | 
        vi_VN	2 người ph	text | 
        vi_VN	2 người phụ	text | 
        vi_VN	2 người phụ t	text | 
        vi_VN	2 người phụ th	text | 
        vi_VN	2 người phụ thu	text | 
        vi_VN	2 người phụ thuộ	text | 
        vi_VN	2 người phụ thuộc	text | 
        vi_VN	1	1 | number@0+1
        vi_VN	1 p	error: Unknown unit p | number@0+1 unit@2+1
        vi_VN	1 ph	error: Unknown unit ph | number@0+1 unit@2+2
        vi_VN	1 phụ	error: Unknown unit phụ | number@0+1 unit@2+3
        vi_VN	1 phụ t	text | 
        vi_VN	1 phụ th	text | 
        vi_VN	1 phụ thu	text | 
        vi_VN	1 phụ thuộ	text | 
        vi_VN	1 phụ thuộc	text | 
        vi_VN	p	error: Unknown variable p | identifier@0+1
        vi_VN	ph	error: Unknown variable ph | identifier@0+2
        vi_VN	phụ	error: Unknown variable phụ | identifier@0+3
        vi_VN	phụ t	text | 
        vi_VN	phụ th	text | 
        vi_VN	phụ thu	text | 
        vi_VN	phụ thuộ	text | 
        vi_VN	phụ thuộc	text | 
        vi_VN	phụ thuộc v	text | 
        vi_VN	phụ thuộc và	text | 
        vi_VN	phụ thuộc vào	text | 
        vi_VN	phụ thuộc vào l	text | 
        vi_VN	phụ thuộc vào lư	text | 
        vi_VN	phụ thuộc vào lươ	text | 
        vi_VN	phụ thuộc vào lươn	text | 
        vi_VN	phụ thuộc vào lương	text | 
        vi_VN	T	error: Unknown variable T | identifier@0+1
        vi_VN	Ti	error: Unknown variable Ti | identifier@0+2
        vi_VN	Tiề	error: Unknown variable Tiề | identifier@0+3
        vi_VN	Tiền	error: Unknown variable Tiền | identifier@0+4
        vi_VN	Tiền l	text | 
        vi_VN	Tiền lư	text | 
        vi_VN	Tiền lươ	text | 
        vi_VN	Tiền lươn	text | 
        vi_VN	Tiền lương	text | 
        vi_VN	Tiền lương 3	text | 
        vi_VN	Tiền lương 30	text | 
        vi_VN	Tiền lương 30t	text | 
        vi_VN	Tiền lương 30tr	text | 
        vi_VN	Tiền lương 30tr #	text | comment@16+1
        vi_VN	Tiền lương 30tr #a	30.000.000 | comment@0+4 comment@5+5 number@11+2 number@13+2 tag@16+2
        vi_VN	Tiền lương 30tr #an	30.000.000 | comment@0+4 comment@5+5 number@11+2 number@13+2 tag@16+3
        vi_VN	lương =	text | 
        vi_VN	lương = 3	3 | identifier@0+5 operator@6+1 number@8+1
        vi_VN	lương = 30	30 | identifier@0+5 operator@6+1 number@8+2
        vi_VN	lương = 30t	30 t | identifier@0+5 operator@6+1 number@8+2 unit@10+1
        vi_VN	lương = 30tr	30.000.000 | identifier@0+5 operator@6+1 number@8+2 number@10+2
        vi_VN	lu	error: Unknown variable lu | identifier@0+2
        vi_VN	luo	error: Unknown variable luo | identifier@0+3
        vi_VN	luon	error: Unknown variable luon | identifier@0+4
        vi_VN	luong	error: Unknown variable luong | identifier@0+5
        vi_VN	luong =	error: Expected an expression. | identifier@0+5 operator@6+1
        vi_VN	luong = 3	3 | identifier@0+5 operator@6+1 number@8+1
        vi_VN	luong = 30	30 | identifier@0+5 operator@6+1 number@8+2
        vi_VN	luong = 30t	30 t | identifier@0+5 operator@6+1 number@8+2 unit@10+1
        vi_VN	luong = 30tr	30.000.000 | identifier@0+5 operator@6+1 number@8+2 number@10+2
        vi_VN	lương *	text | 
        vi_VN	lương * 1	error: Unknown variable lương | identifier@0+5 operator@6+1 number@8+1
        vi_VN	lương * 12	error: Unknown variable lương | identifier@0+5 operator@6+1 number@8+2
        vi_VN	Lương thự	text | 
        vi_VN	Lương thực	text | 
        vi_VN	Lương thực n	text | 
        vi_VN	Lương thực nh	text | 
        vi_VN	Lương thực nhậ	text | 
        vi_VN	Lương thực nhận	text | 
        vi_VN	Lương thực nhận:	text | 
        vi_VN	Lương thực nhận: 2	2 | comment@0+5 comment@6+4 comment@11+4 comment@15+1 number@17+1
        vi_VN	Lương thực nhận: 25	25 | comment@0+5 comment@6+4 comment@11+4 comment@15+1 number@17+2
        vi_VN	Lương thực nhận: 25t	25 t | comment@0+5 comment@6+4 comment@11+4 comment@15+1 number@17+2 unit@19+1
        vi_VN	Lương thực nhận: 25tr	25.000.000 | comment@0+5 comment@6+4 comment@11+4 comment@15+1 number@17+2 number@19+2
        vi_VN	lương t	text | 
        vi_VN	lương th	text | 
        vi_VN	lương thự	text | 
        vi_VN	lương thực	text | 
        vi_VN	lương thực n	text | 
        vi_VN	lương thực nh	text | 
        vi_VN	lương thực nhậ	text | 
        vi_VN	lương thực nhận	text | 
        vi_VN	net =	error: Expected an expression. | identifier@0+3 operator@4+1
        vi_VN	net = 5	5 | identifier@0+3 operator@4+1 number@6+1
        vi_VN	gross =	error: Expected an expression. | identifier@0+5 operator@6+1
        vi_VN	gross = 1	1 | identifier@0+5 operator@6+1 number@8+1
        vi_VN	gross = 10	10 | identifier@0+5 operator@6+1 number@8+2
        vi_VN	net +	error: Expected an expression. | identifier@0+3 operator@4+1
        vi_VN	net + g	error: Unknown variable net | identifier@0+3 operator@4+1 identifier@6+1
        vi_VN	net + gr	error: Unknown variable net | identifier@0+3 operator@4+1 identifier@6+2
        vi_VN	net + gro	error: Unknown variable net | identifier@0+3 operator@4+1 identifier@6+3
        vi_VN	net + gros	error: Unknown variable net | identifier@0+3 operator@4+1 identifier@6+4
        vi_VN	net + gross	error: Unknown variable net | identifier@0+3 operator@4+1 identifier@6+5
        vi_VN	Lương net t	text | 
        vi_VN	Lương net th	text | 
        vi_VN	Lương net thá	text | 
        vi_VN	Lương net thán	text | 
        vi_VN	Lương net tháng	text | 
        vi_VN	Lương net tháng 1	text | 
        vi_VN	Lương net tháng 12	text | 
        vi_VN	Lương r	text | 
        vi_VN	Lương rò	text | 
        vi_VN	Lương ròn	text | 
        vi_VN	Lương ròng	text | 
        vi_VN	Lương ròng 2	text | 
        vi_VN	Lương ròng 25	text | 
        vi_VN	Lương ròng 25t	text | 
        vi_VN	Lương ròng 25tr	text | 
        vi_VN	lương c	text | 
        vi_VN	lương cơ	text | 
        vi_VN	lương cơ b	text | 
        vi_VN	lương cơ bả	text | 
        vi_VN	lương cơ bản	text | 
        vi_VN	lương cơ bản 3	text | 
        vi_VN	lương cơ bản 30	text | 
        vi_VN	lương cơ bản 30t	text | 
        vi_VN	lương cơ bản 30tr	text | 
        vi_VN	Lương tă	text | 
        vi_VN	Lương tăn	text | 
        vi_VN	Lương tăng	text | 
        vi_VN	Lương tăng 1	text | 
        vi_VN	Lương tăng 10	text | 
        vi_VN	Lương tăng 10%	text | 
        vi_VN	lương 30tr +	text | 
        vi_VN	lương 30tr + 2	text | 
        vi_VN	lương 30tr + 2t	text | 
        vi_VN	lương 30tr + 2tr	text | 
        vi_VN	Lương 30tr #	text | comment@11+1
        vi_VN	Lương 30tr #a	30.000.000 | comment@0+5 number@6+2 number@8+2 tag@11+2
        vi_VN	Lương 30tr #an	30.000.000 | comment@0+5 number@6+2 number@8+2 tag@11+3
        vi_VN	N	error: Unknown variable N | identifier@0+1
        vi_VN	Ne	error: Unknown variable Ne | identifier@0+2
        vi_VN	Net	error: Unknown variable Net | identifier@0+3
        vi_VN	Net w	text | 
        vi_VN	Net wo	text | 
        vi_VN	Net wor	text | 
        vi_VN	Net wort	text | 
        vi_VN	Net worth	text | 
        vi_VN	Net worth 2	text | 
        vi_VN	Net worth 2 t	text | 
        vi_VN	Net worth 2 tỷ	text | 
        vi_VN	net 5tr #	error: Unexpected token after the expression. | identifier@0+3 number@4+1 identifier@5+2 comment@8+1
        vi_VN	net 5tr #a	5.000.000 | comment@0+3 number@4+1 number@5+2 tag@8+2
        vi_VN	net 5tr #an	5.000.000 | comment@0+3 number@4+1 number@5+2 tag@8+3
        vi_VN	gross m	text | 
        vi_VN	gross ma	text | 
        vi_VN	gross mar	text | 
        vi_VN	gross marg	text | 
        vi_VN	gross margi	text | 
        vi_VN	gross margin	text | 
        vi_VN	gross margin 2	text | 
        vi_VN	gross margin 20	text | 
        vi_VN	gross margin 20%	text | 
        vi_VN	H	error: Unknown variable H | identifier@0+1
        vi_VN	Hợ	error: Unknown variable Hợ | identifier@0+2
        vi_VN	Hợp	error: Unknown variable Hợp | identifier@0+3
        vi_VN	Hợp đ	text | 
        vi_VN	Hợp đồ	text | 
        vi_VN	Hợp đồn	text | 
        vi_VN	Hợp đồng	text | 
        vi_VN	Hợp đồng p	text | 
        vi_VN	Hợp đồng ph	text | 
        vi_VN	Hợp đồng phụ	text | 
        vi_VN	Hợp đồng phụ t	text | 
        vi_VN	Hợp đồng phụ th	text | 
        vi_VN	Hợp đồng phụ thu	text | 
        vi_VN	Hợp đồng phụ thuộ	text | 
        vi_VN	Hợp đồng phụ thuộc	text | 
        vi_VN	Hợp đồng phụ thuộc v	text | 
        vi_VN	Hợp đồng phụ thuộc vù	text | 
        vi_VN	Hợp đồng phụ thuộc vùn	text | 
        vi_VN	Hợp đồng phụ thuộc vùng	text | 
        vi_VN	Hợp đồng phụ thuộc vùng 1	text | 
        vi_VN	vù	error: Unknown variable vù | identifier@0+2
        vi_VN	vùn	error: Unknown variable vùn | identifier@0+3
        vi_VN	vùng	error: Unknown variable vùng | identifier@0+4
        vi_VN	vùng 1	text | 
        vi_VN	Lương v	text | 
        vi_VN	Lương vù	text | 
        vi_VN	Lương vùn	text | 
        vi_VN	Lương vùng	text | 
        vi_VN	Lương vùng 1	text | 
        vi_VN	lương gross v	text | 
        vi_VN	lương gross vù	text | 
        vi_VN	lương gross vùn	text | 
        vi_VN	lương gross vùng	text | 
        vi_VN	lương gross vùng 1	text | 
        vi_VN	lương gross 30tr 2	text | 
        vi_VN	lương gross 30tr 2 n	text | 
        vi_VN	lương gross 30tr 2 ng	text | 
        vi_VN	lương gross 30tr 2 ngư	text | 
        vi_VN	lương gross 30tr 2 ngườ	text | 
        vi_VN	lương gross 30tr 2 người	text | 
        vi_VN	lương gross 30tr 2 người p	text | 
        vi_VN	lương gross 30tr 2 người ph	text | 
        vi_VN	lương gross 30tr 2 người phụ	text | 
        vi_VN	lương gross 30tr 2 người phụ t	text | 
        vi_VN	lương gross 30tr 2 người phụ th	text | 
        vi_VN	lương gross 30tr 2 người phụ thu	text | 
        vi_VN	lương gross 30tr 2 người phụ thuộ	text | 
        vi_VN	lương gross 30tr 2 người phụ thuộc	text | 
        vi_VN	lương gross 30tr 2 người phụ thuộc v	text | 
        vi_VN	lương gross 30tr 2 người phụ thuộc vù	text | 
        vi_VN	lương gross 30tr 2 người phụ thuộc vùn	text | 
        vi_VN	lương gross 30tr 2 người phụ thuộc vùng	text | 
        vi_VN	lương gross 30tr 2 người phụ thuộc vùng 2	text | 
        vi_VN	lương net 2	text | 
        vi_VN	lương net 25	text | 
        vi_VN	lương net 25t	text | 
        vi_VN	lương net 25tr	text | 
        vi_VN	lương net 25tr 1	text | 
        vi_VN	lương net 25tr 1 p	text | 
        vi_VN	lương net 25tr 1 ph	text | 
        vi_VN	lương net 25tr 1 phụ	text | 
        vi_VN	lương net 25tr 1 phụ t	text | 
        vi_VN	lương net 25tr 1 phụ th	text | 
        vi_VN	lương net 25tr 1 phụ thu	text | 
        vi_VN	lương net 25tr 1 phụ thuộ	text | 
        vi_VN	lương net 25tr 1 phụ thuộc	text | 
        vi_VN	lương net 25tr 1 phụ thuộc v	text | 
        vi_VN	lương net 25tr 1 phụ thuộc vù	text | 
        vi_VN	lương net 25tr 1 phụ thuộc vùn	text | 
        vi_VN	lương net 25tr 1 phụ thuộc vùng	text | 
        vi_VN	lương net 25tr 1 phụ thuộc vùng 4	text | 
        vi_VN	Lương thực nhận 2	text | 
        vi_VN	Lương thực nhận 25	text | 
        vi_VN	Lương thực nhận 25t	text | 
        vi_VN	Lương thực nhận 25tr	text | 
        vi_VN	Lương thực nhận 25tr 1	text | 
        vi_VN	Lương thực nhận 25tr 1 p	text | 
        vi_VN	Lương thực nhận 25tr 1 ph	text | 
        vi_VN	Lương thực nhận 25tr 1 phụ	text | 
        vi_VN	Lương thực nhận 25tr 1 phụ t	text | 
        vi_VN	Lương thực nhận 25tr 1 phụ th	text | 
        vi_VN	Lương thực nhận 25tr 1 phụ thu	text | 
        vi_VN	Lương thực nhận 25tr 1 phụ thuộ	text | 
        vi_VN	Lương thực nhận 25tr 1 phụ thuộc	text | 
        vi_VN	luong g	text | 
        vi_VN	luong gr	text | 
        vi_VN	luong gro	text | 
        vi_VN	luong gros	text | 
        vi_VN	luong gross	text | 
        vi_VN	luong gross 3	text | 
        vi_VN	luong gross 30	text | 
        vi_VN	luong gross 30 t	text | 
        vi_VN	luong gross 30 tr	text | 
        vi_VN	luong gross 30 tri	text | 
        vi_VN	luong gross 30 trie	text | 
        vi_VN	luong gross 30 trieu	text | 
        vi_VN	luong gross 30 trieu 1	text | 
        vi_VN	luong gross 30 trieu 1 n	text | 
        vi_VN	luong gross 30 trieu 1 ng	text | 
        vi_VN	luong gross 30 trieu 1 ngu	text | 
        vi_VN	luong gross 30 trieu 1 nguo	text | 
        vi_VN	luong gross 30 trieu 1 nguoi	text | 
        vi_VN	luong gross 30 trieu 1 nguoi p	text | 
        vi_VN	luong gross 30 trieu 1 nguoi ph	text | 
        vi_VN	luong gross 30 trieu 1 nguoi phu	text | 
        vi_VN	luong gross 30 trieu 1 nguoi phu t	text | 
        vi_VN	luong gross 30 trieu 1 nguoi phu th	text | 
        vi_VN	luong gross 30 trieu 1 nguoi phu thu	text | 
        vi_VN	luong gross 30 trieu 1 nguoi phu thuo	text | 
        vi_VN	luong gross 30 trieu 1 nguoi phu thuoc	text | 
        vi_VN	luong gross 30 trieu 1 nguoi phu thuoc v	text | 
        vi_VN	luong gross 30 trieu 1 nguoi phu thuoc vu	text | 
        vi_VN	luong gross 30 trieu 1 nguoi phu thuoc vun	text | 
        vi_VN	luong gross 30 trieu 1 nguoi phu thuoc vung	text | 
        vi_VN	luong gross 30 trieu 1 nguoi phu thuoc vung 3	text | 
        vi_VN	lương gross 300	text | 
        vi_VN	lương gross 3000	text | 
        vi_VN	lương gross 30000	text | 
        vi_VN	lương gross 300000	text | 
        vi_VN	lương gross 3000000	text | 
        vi_VN	lương gross 30000000	text | 
        vi_VN	lương net p	text | 
        vi_VN	lương net pr	text | 
        vi_VN	lương net pre	text | 
        vi_VN	lương net prev	text | 
        vi_VN	lương gross li	text | 
        vi_VN	lương gross lin	text | 
        vi_VN	lương gross line	text | 
        vi_VN	lương gross line1	text | 
        vi_VN	lương gross 30tr vùng 5	text | 
        vi_VN	lương gross 30tr vùng 5 #	text | comment@24+1
        vi_VN	lương gross 30tr vùng 5 #a	text | tag@24+2
        vi_VN	lương gross 30tr vùng 5 #an	text | tag@24+3
        vi_VN	Lương tháng 12: l	text | 
        vi_VN	Lương tháng 12: lư	text | 
        vi_VN	Lương tháng 12: lươ	text | 
        vi_VN	Lương tháng 12: lươn	text | 
        vi_VN	Lương tháng 12: lương	text | 
        vi_VN	Lương tháng 12: lương g	text | 
        vi_VN	Lương tháng 12: lương gr	text | 
        vi_VN	Lương tháng 12: lương gro	text | 
        vi_VN	Lương tháng 12: lương gros	text | 
        vi_VN	Lương tháng 12: lương gross	text | 
        vi_VN	Lương tháng 12: lương gross 3	text | 
        vi_VN	Lương tháng 12: lương gross 30	text | 
        vi_VN	Lương tháng 12: lương gross 30t	text | 
        vi_VN	Lương tháng 12: lương gross 30tr	text | 
        vi_VN	Lương tháng 12: lương gross 30tr v	text | 
        vi_VN	Lương tháng 12: lương gross 30tr vù	text | 
        vi_VN	Lương tháng 12: lương gross 30tr vùn	text | 
        vi_VN	Lương tháng 12: lương gross 30tr vùng	text | 
        vi_VN	Lương tháng 12: lương gross 30tr vùng 5	text | 
        vi_VN	lương gross 30000000 v	text | 
        vi_VN	lương gross 30000000 vù	text | 
        vi_VN	lương gross 30000000 vùn	text | 
        vi_VN	lương gross 30000000 vùng	text | 
        vi_VN	lương gross 30000000 vùng 5	text | 
        vi_VN	lương gross 30000000 vùng 5 b	text | 
        vi_VN	lương gross 30000000 vùng 5 bằ	text | 
        vi_VN	lương gross 30000000 vùng 5 bằn	text | 
        vi_VN	lương gross 30000000 vùng 5 bằng	text | 
        vi_VN	lương gross 30000000 vùng 5 bằng c	text | 
        vi_VN	lương gross 30000000 vùng 5 bằng ch	text | 
        vi_VN	lương gross 30000000 vùng 5 bằng chữ	text | 
        vi_VN	lương gross 30tr U	text | 
        vi_VN	lương gross 30tr US	text | 
        vi_VN	lương gross 30tr USD	text | 
        vi_VN	lương gross 30tr USD #	text | comment@21+1
        vi_VN	lương gross 30tr USD #a	30.000.000 USD | comment@0+5 comment@6+5 number@12+2 number@14+2 currency@17+3 tag@21+2
        vi_VN	lương gross 30tr USD #an	30.000.000 USD | comment@0+5 comment@6+5 number@12+2 number@14+2 currency@17+3 tag@21+3
        vi_VN	Lương: l	text | 
        vi_VN	Lương: lư	text | 
        vi_VN	Lương: lươ	text | 
        vi_VN	Lương: lươn	text | 
        vi_VN	Lương: lương	text | 
        vi_VN	Lương: lương g	text | 
        vi_VN	Lương: lương gr	text | 
        vi_VN	Lương: lương gro	text | 
        vi_VN	Lương: lương gros	text | 
        vi_VN	Lương: lương gross	text | 
        vi_VN	Lương: lương gross 3	text | 
        vi_VN	Lương: lương gross 30	text | 
        vi_VN	Lương: lương gross 30t	text | 
        vi_VN	Lương: lương gross 30tr	text | 
        vi_VN	Lương: lương gross 30tr U	text | 
        vi_VN	Lương: lương gross 30tr US	text | 
        vi_VN	Lương: lương gross 30tr USD	text | 
        vi_VN	lương gross 30 U	text | 
        vi_VN	lương gross 30 US	text | 
        vi_VN	lương gross 30 USD	text | 
        vi_VN	lương gross 30 USD b	text | 
        vi_VN	lương gross 30 USD bằ	text | 
        vi_VN	lương gross 30 USD bằn	text | 
        vi_VN	lương gross 30 USD bằng	text | 
        vi_VN	lương gross 30 USD bằng c	text | 
        vi_VN	lương gross 30 USD bằng ch	text | 
        vi_VN	lương gross 30 USD bằng chữ	text | 
        vi_VN	lương gross (-	text | 
        vi_VN	lương gross (-1	text | 
        vi_VN	lương gross (-1)	text | 
        vi_VN	lương gross (-1) #	text | comment@17+1
        vi_VN	lương gross (-1) #a	text | tag@17+2
        vi_VN	lương gross (-1) #an	text | tag@17+3
        vi_VN	lương gross (5	text | 
        vi_VN	lương gross (5%	text | 
        vi_VN	lương gross (5%)	text | 
        vi_VN	lương gross (5%) b	text | 
        vi_VN	lương gross (5%) bằ	text | 
        vi_VN	lương gross (5%) bằn	text | 
        vi_VN	lương gross (5%) bằng	text | 
        vi_VN	lương gross (5%) bằng c	text | 
        vi_VN	lương gross (5%) bằng ch	text | 
        vi_VN	lương gross (5%) bằng chữ	text | 
        vi_VN	(	error: Expected an expression. | delimiter@0+1
        vi_VN	(l	error: Expected a closing parenthesis. | delimiter@0+1 identifier@1+1
        vi_VN	(lư	text | 
        vi_VN	(lươ	text | 
        vi_VN	(lươn	text | 
        vi_VN	(lương	text | 
        vi_VN	(lương g	text | 
        vi_VN	(lương gr	text | 
        vi_VN	(lương gro	text | 
        vi_VN	(lương gros	text | 
        vi_VN	(lương gross	text | 
        vi_VN	(lương gross 3	text | 
        vi_VN	(lương gross 30	text | 
        vi_VN	(lương gross 30t	text | 
        vi_VN	(lương gross 30tr	text | 
        vi_VN	(lương gross 30tr v	text | 
        vi_VN	(lương gross 30tr vù	text | 
        vi_VN	(lương gross 30tr vùn	text | 
        vi_VN	(lương gross 30tr vùng	text | 
        vi_VN	(lương gross 30tr vùng 5	text | 
        vi_VN	(lương gross 30tr vùng 5)	text | 
        vi_VN	(lương gross 30tr vùng 5) đ	text | 
        vi_VN	(lương gross 30tr vùng 5) đề	text | 
        vi_VN	(lương gross 30tr vùng 5) đề x	text | 
        vi_VN	(lương gross 30tr vùng 5) đề xu	text | 
        vi_VN	(lương gross 30tr vùng 5) đề xuấ	text | 
        vi_VN	(lương gross 30tr vùng 5) đề xuất	text | 
        vi_VN	10	10 | number@0+2
        vi_VN	10 +	error: Expected an expression. | number@0+2 operator@3+1
        vi_VN	10 + (	error: Expected an expression. | number@0+2 operator@3+1 delimiter@5+1
        vi_VN	10 + (l	error: Expected a closing parenthesis. | number@0+2 operator@3+1 delimiter@5+1 identifier@6+1
        vi_VN	10 + (lư	text | 
        vi_VN	10 + (lươ	text | 
        vi_VN	10 + (lươn	text | 
        vi_VN	10 + (lương	text | 
        vi_VN	10 + (lương g	text | 
        vi_VN	10 + (lương gr	text | 
        vi_VN	10 + (lương gro	text | 
        vi_VN	10 + (lương gros	text | 
        vi_VN	10 + (lương gross	text | 
        vi_VN	10 + (lương gross 3	text | 
        vi_VN	10 + (lương gross 30	text | 
        vi_VN	10 + (lương gross 30t	text | 
        vi_VN	10 + (lương gross 30tr	text | 
        vi_VN	10 + (lương gross 30tr v	text | 
        vi_VN	10 + (lương gross 30tr vù	text | 
        vi_VN	10 + (lương gross 30tr vùn	text | 
        vi_VN	10 + (lương gross 30tr vùng	text | 
        vi_VN	10 + (lương gross 30tr vùng 5	text | 
        vi_VN	10 + (lương gross 30tr vùng 5)	text | 
        vi_VN	10 + (lương gross 30tr vùng 5) =	text | 
        vi_VN	10 + (lương gross 30tr vùng 5) = 0	text | 
        vi_VN	vay (lương gross 30tr vùng 5)	text | 
        vi_VN	vay (lương gross 30tr vùng 5) 1	text | 
        vi_VN	vay (lương gross 30tr vùng 5) 10	text | 
        vi_VN	vay (lương gross 30tr vùng 5) 10%	text | 
        vi_VN	vay (lương gross 30tr vùng 5) 10%/	text | 
        vi_VN	vay (lương gross 30tr vùng 5) 10%/n	text | 
        vi_VN	vay (lương gross 30tr vùng 5) 10%/nă	text | 
        vi_VN	vay (lương gross 30tr vùng 5) 10%/năm	text | 
        vi_VN	vay (lương gross 30tr vùng 5) 10%/năm 1	text | 
        vi_VN	vay (lương gross 30tr vùng 5) 10%/năm 1 n	text | 
        vi_VN	vay (lương gross 30tr vùng 5) 10%/năm 1 nă	text | 
        vi_VN	vay (lương gross 30tr vùng 5) 10%/năm 1 năm	text | 
        vi_VN	vay (lương gross 30tr vùng 5 +	text | 
        vi_VN	vay (lương gross 30tr vùng 5 +)	text | 
        vi_VN	vay (lương gross 30tr vùng 5 +) 1	text | 
        vi_VN	vay (lương gross 30tr vùng 5 +) 10	text | 
        vi_VN	vay (lương gross 30tr vùng 5 +) 10%	text | 
        vi_VN	vay (lương gross 30tr vùng 5 +) 10%/	text | 
        vi_VN	vay (lương gross 30tr vùng 5 +) 10%/n	text | 
        vi_VN	vay (lương gross 30tr vùng 5 +) 10%/nă	text | 
        vi_VN	vay (lương gross 30tr vùng 5 +) 10%/năm	text | 
        vi_VN	vay (lương gross 30tr vùng 5 +) 10%/năm 1	text | 
        vi_VN	vay (lương gross 30tr vùng 5 +) 10%/năm 1 n	text | 
        vi_VN	vay (lương gross 30tr vùng 5 +) 10%/năm 1 nă	text | 
        vi_VN	vay (lương gross 30tr vùng 5 +) 10%/năm 1 năm	text | 
        vi_VN	lương gross 30tr 1	text | 
        vi_VN	lương gross 30tr 1,	text | 
        vi_VN	lương gross 30tr 1,5	text | 
        vi_VN	lương gross 30tr 1,5 p	text | 
        vi_VN	lương gross 30tr 1,5 ph	text | 
        vi_VN	lương gross 30tr 1,5 phụ	text | 
        vi_VN	lương gross 30tr 1,5 phụ t	text | 
        vi_VN	lương gross 30tr 1,5 phụ th	text | 
        vi_VN	lương gross 30tr 1,5 phụ thu	text | 
        vi_VN	lương gross 30tr 1,5 phụ thuộ	text | 
        vi_VN	lương gross 30tr 1,5 phụ thuộc	text | 
        vi_VN	lương gross 30tr 1,5 phụ thuộc #	text | comment@31+1
        vi_VN	lương gross 30tr 1,5 phụ thuộc #a	text | tag@31+2
        vi_VN	lương gross 30tr 1,5 phụ thuộc #an	text | tag@31+3
        vi_VN	(lương gross 30tr)	text | 
        vi_VN	(lương gross 30tr) đ	text | 
        vi_VN	(lương gross 30tr) đề	text | 
        vi_VN	(lương gross 30tr) đề x	text | 
        vi_VN	(lương gross 30tr) đề xu	text | 
        vi_VN	(lương gross 30tr) đề xuấ	text | 
        vi_VN	(lương gross 30tr) đề xuất	text | 
        vi_VN	vay (v	text | 
        vi_VN	vay (va	text | 
        vi_VN	vay (vay	text | 
        vi_VN	vay (vay (	text | 
        vi_VN	vay (vay (5	text | 
        vi_VN	vay (vay (50	text | 
        vi_VN	vay (vay (500	text | 
        vi_VN	vay (vay (5000	text | 
        vi_VN	vay (vay (50000	text | 
        vi_VN	vay (vay (500000	text | 
        vi_VN	vay (vay (5000000	text | 
        vi_VN	vay (vay (50000000	text | 
        vi_VN	vay (vay (500000000	text | 
        vi_VN	vay (vay (500000000)	text | 
        vi_VN	vay (vay (500000000) 0	text | 
        vi_VN	vay (vay (500000000) 0%	text | 
        vi_VN	vay (vay (500000000) 0%/	text | 
        vi_VN	vay (vay (500000000) 0%/n	text | 
        vi_VN	vay (vay (500000000) 0%/nă	text | 
        vi_VN	vay (vay (500000000) 0%/năm	text | 
        vi_VN	vay (vay (500000000) 0%/năm 1	text | 
        vi_VN	vay (vay (500000000) 0%/năm 1 n	text | 
        vi_VN	vay (vay (500000000) 0%/năm 1 nă	text | 
        vi_VN	vay (vay (500000000) 0%/năm 1 năm	text | 
        vi_VN	vay (vay (500000000) 0%/năm 1 năm)	text | 
        vi_VN	vay (vay (500000000) 0%/năm 1 năm) 0	text | 
        vi_VN	vay (vay (500000000) 0%/năm 1 năm) 0%	text | 
        vi_VN	vay (vay (500000000) 0%/năm 1 năm) 0%/	text | 
        vi_VN	vay (vay (500000000) 0%/năm 1 năm) 0%/n	text | 
        vi_VN	vay (vay (500000000) 0%/năm 1 năm) 0%/nă	text | 
        vi_VN	vay (vay (500000000) 0%/năm 1 năm) 0%/năm	text | 
        vi_VN	vay (vay (500000000) 0%/năm 1 năm) 0%/năm 1	text | 
        vi_VN	vay (vay (500000000) 0%/năm 1 năm) 0%/năm 1 n	text | 
        vi_VN	vay (vay (500000000) 0%/năm 1 năm) 0%/năm 1 nă	text | 
        vi_VN	vay (vay (500000000) 0%/năm 1 năm) 0%/năm 1 năm	3.472.222,22 | keyword@0+3 delimiter@4+1 keyword@5+3 delimiter@9+1 number@10+9 delimiter@19+1 number@21+1 operator@22+1 operator@23+1 unit@24+3 number@28+1 unit@30+3 delimiter@33+1 number@35+1 operator@36+1 operator@37+1 unit@38+3 number@42+1 unit@44+3
        en_US	l	error: Unknown variable l | identifier@0+1
        en_US	lư	error: Unknown variable lư | identifier@0+2
        en_US	lươ	error: Unknown variable lươ | identifier@0+3
        en_US	lươn	error: Unknown variable lươn | identifier@0+4
        en_US	lương	error: Unknown variable lương | identifier@0+5
        en_US	lương g	text | 
        en_US	lương gr	text | 
        en_US	lương gro	text | 
        en_US	lương gros	text | 
        en_US	lương gross	text | 
        en_US	lương gross (	text | 
        en_US	lương gross (l	text | 
        en_US	lương gross (lư	text | 
        en_US	lương gross (lươ	text | 
        en_US	lương gross (lươn	text | 
        en_US	lương gross (lương	text | 
        en_US	lương gross (lương g	text | 
        en_US	lương gross (lương gr	text | 
        en_US	lương gross (lương gro	text | 
        en_US	lương gross (lương gros	text | 
        en_US	lương gross (lương gross	text | 
        en_US	lương gross (lương gross 3	text | 
        en_US	lương gross (lương gross 30	text | 
        en_US	lương gross (lương gross 30t	text | 
        en_US	lương gross (lương gross 30tr	text | 
        en_US	lương gross (lương gross 30tr v	text | 
        en_US	lương gross (lương gross 30tr vù	text | 
        en_US	lương gross (lương gross 30tr vùn	text | 
        en_US	lương gross (lương gross 30tr vùng	text | 
        en_US	lương gross (lương gross 30tr vùng 5	text | 
        en_US	lương gross (lương gross 30tr vùng 5)	text | 
        en_US	lương gross (lương gross 30tr vùng 5) g	text | 
        en_US	lương gross (lương gross 30tr vùng 5) gh	text | 
        en_US	lương gross (lương gross 30tr vùng 5) ghi	text | 
        en_US	lương gross (lương gross 30tr vùng 5) ghi c	text | 
        en_US	lương gross (lương gross 30tr vùng 5) ghi ch	text | 
        en_US	lương gross (lương gross 30tr vùng 5) ghi chú	text | 
        en_US	lương gross (lương gross 30tr vùng 5 g	text | 
        en_US	lương gross (lương gross 30tr vùng 5 gh	text | 
        en_US	lương gross (lương gross 30tr vùng 5 ghi	text | 
        en_US	lương gross (lương gross 30tr vùng 5 ghi c	text | 
        en_US	lương gross (lương gross 30tr vùng 5 ghi ch	text | 
        en_US	lương gross (lương gross 30tr vùng 5 ghi chú	text | 
        en_US	lương n	text | 
        en_US	lương ne	text | 
        en_US	lương net	text | 
        en_US	lương net (	text | 
        en_US	lương net (l	text | 
        en_US	lương net (lư	text | 
        en_US	lương net (lươ	text | 
        en_US	lương net (lươn	text | 
        en_US	lương net (lương	text | 
        en_US	lương net (lương g	text | 
        en_US	lương net (lương gr	text | 
        en_US	lương net (lương gro	text | 
        en_US	lương net (lương gros	text | 
        en_US	lương net (lương gross	text | 
        en_US	lương net (lương gross 3	text | 
        en_US	lương net (lương gross 30	text | 
        en_US	lương net (lương gross 30t	text | 
        en_US	lương net (lương gross 30tr	text | 
        en_US	lương net (lương gross 30tr 1	text | 
        en_US	lương net (lương gross 30tr 1,	text | 
        en_US	lương net (lương gross 30tr 1,5	text | 
        en_US	lương net (lương gross 30tr 1,5 p	text | 
        en_US	lương net (lương gross 30tr 1,5 ph	text | 
        en_US	lương net (lương gross 30tr 1,5 phụ	text | 
        en_US	lương net (lương gross 30tr 1,5 phụ t	text | 
        en_US	lương net (lương gross 30tr 1,5 phụ th	text | 
        en_US	lương net (lương gross 30tr 1,5 phụ thu	text | 
        en_US	lương net (lương gross 30tr 1,5 phụ thuộ	text | 
        en_US	lương net (lương gross 30tr 1,5 phụ thuộc	text | 
        en_US	lương gross (lu	text | 
        en_US	lương gross (luo	text | 
        en_US	lương gross (luon	text | 
        en_US	lương gross (luong	text | 
        en_US	lương gross (luong n	text | 
        en_US	lương gross (luong ne	text | 
        en_US	lương gross (luong net	text | 
        en_US	lương gross (luong net 3	text | 
        en_US	lương gross (luong net 30	text | 
        en_US	lương gross (luong net 30t	text | 
        en_US	lương gross (luong net 30tr	text | 
        en_US	lương gross (luong net 30tr v	text | 
        en_US	lương gross (luong net 30tr vù	text | 
        en_US	lương gross (luong net 30tr vùn	text | 
        en_US	lương gross (luong net 30tr vùng	text | 
        en_US	lương gross (luong net 30tr vùng 9	text | 
        en_US	lương gross (lương gross 30tr vùng 5) v	text | 
        en_US	lương gross (lương gross 30tr vùng 5) vù	text | 
        en_US	lương gross (lương gross 30tr vùng 5) vùn	text | 
        en_US	lương gross (lương gross 30tr vùng 5) vùng	text | 
        en_US	v	error: Unknown variable v | identifier@0+1
        en_US	va	error: Unknown variable va | identifier@0+2
        en_US	vay	error: Unknown variable vay | identifier@0+3
        en_US	vay (	text | 
        en_US	vay (l	text | 
        en_US	vay (lư	text | 
        en_US	vay (lươ	text | 
        en_US	vay (lươn	text | 
        en_US	vay (lương	text | 
        en_US	vay (lương g	text | 
        en_US	vay (lương gr	text | 
        en_US	vay (lương gro	text | 
        en_US	vay (lương gros	text | 
        en_US	vay (lương gross	text | 
        en_US	vay (lương gross 3	text | 
        en_US	vay (lương gross 30	text | 
        en_US	vay (lương gross 30t	text | 
        en_US	vay (lương gross 30tr	text | 
        en_US	vay (lương gross 30tr v	text | 
        en_US	vay (lương gross 30tr vù	text | 
        en_US	vay (lương gross 30tr vùn	text | 
        en_US	vay (lương gross 30tr vùng	text | 
        en_US	vay (lương gross 30tr vùng 5	text | 
        en_US	G	error: Unknown variable G | identifier@0+1
        en_US	Gh	error: Unknown variable Gh | identifier@0+2
        en_US	Ghi	error: Unknown variable Ghi | identifier@0+3
        en_US	Ghi c	text | 
        en_US	Ghi ch	text | 
        en_US	Ghi chú	text | 
        en_US	Ghi chú (	text | 
        en_US	Ghi chú (l	text | 
        en_US	Ghi chú (lư	text | 
        en_US	Ghi chú (lươ	text | 
        en_US	Ghi chú (lươn	text | 
        en_US	Ghi chú (lương	text | 
        en_US	Ghi chú (lương g	text | 
        en_US	Ghi chú (lương gr	text | 
        en_US	Ghi chú (lương gro	text | 
        en_US	Ghi chú (lương gros	text | 
        en_US	Ghi chú (lương gross	text | 
        en_US	Ghi chú (lương gross 3	text | 
        en_US	Ghi chú (lương gross 30	text | 
        en_US	Ghi chú (lương gross 30t	text | 
        en_US	Ghi chú (lương gross 30tr	text | 
        en_US	Ghi chú (lương gross 30tr v	text | 
        en_US	Ghi chú (lương gross 30tr vù	text | 
        en_US	Ghi chú (lương gross 30tr vùn	text | 
        en_US	Ghi chú (lương gross 30tr vùng	text | 
        en_US	Ghi chú (lương gross 30tr vùng 5	text | 
        en_US	lương gross -	text | 
        en_US	lương gross -1	text | 
        en_US	lương gross -1t	text | 
        en_US	lương gross -1tr	text | 
        en_US	lương gross 3	text | 
        en_US	lương gross 30	text | 
        en_US	lương gross 30t	text | 
        en_US	lương gross 30tr	text | 
        en_US	lương gross 30tr v	text | 
        en_US	lương gross 30tr vù	text | 
        en_US	lương gross 30tr vùn	text | 
        en_US	lương gross 30tr vùng	text | 
        en_US	lương gross 30tr vùng -	text | 
        en_US	lương gross 30tr vùng -1	text | 
        en_US	lương gross 30tr vùng V	text | 
        en_US	lương gross 30tr -	text | 
        en_US	lương gross 30tr -1	text | 
        en_US	lương gross 30tr -1 p	text | 
        en_US	lương gross 30tr -1 ph	text | 
        en_US	lương gross 30tr -1 phụ	text | 
        en_US	lương gross 30tr -1 phụ t	text | 
        en_US	lương gross 30tr -1 phụ th	text | 
        en_US	lương gross 30tr -1 phụ thu	text | 
        en_US	lương gross 30tr -1 phụ thuộ	text | 
        en_US	lương gross 30tr -1 phụ thuộc	text | 
        en_US	lương gross 30tr vùng 2	text | 
        en_US	lương gross 30tr vùng 2 1	text | 
        en_US	lương gross 30tr vùng 2 1 p	text | 
        en_US	lương gross 30tr vùng 2 1 ph	text | 
        en_US	lương gross 30tr vùng 2 1 phụ	text | 
        en_US	lương gross 30tr vùng 2 1 phụ t	text | 
        en_US	lương gross 30tr vùng 2 1 phụ th	text | 
        en_US	lương gross 30tr vùng 2 1 phụ thu	text | 
        en_US	lương gross 30tr vùng 2 1 phụ thuộ	text | 
        en_US	lương gross 30tr vùng 2 1 phụ thuộc	text | 
        en_US	L	error: Unknown variable L | identifier@0+1
        en_US	Lư	error: Unknown variable Lư | identifier@0+2
        en_US	Lươ	error: Unknown variable Lươ | identifier@0+3
        en_US	Lươn	error: Unknown variable Lươn | identifier@0+4
        en_US	Lương	error: Unknown variable Lương | identifier@0+5
        en_US	Lương:	text | 
        en_US	Lương: 3	3 | comment@0+5 comment@5+1 number@7+1
        en_US	Lương: 30	30 | comment@0+5 comment@5+1 number@7+2
        en_US	Lương: 30t	30 t | comment@0+5 comment@5+1 number@7+2 unit@9+1
        en_US	Lương: 30tr	30,000,000 | comment@0+5 comment@5+1 number@7+2 number@9+2
        en_US	Lương t	text | 
        en_US	Lương th	text | 
        en_US	Lương thá	text | 
        en_US	Lương thán	text | 
        en_US	Lương tháng	text | 
        en_US	Lương tháng 1	text | 
        en_US	Lương tháng 12	text | 
        en_US	Lương tháng 12 #	text | comment@15+1
        en_US	Lương tháng 12 #a	12 | comment@0+5 comment@6+5 number@12+2 tag@15+2
        en_US	Lương tháng 12 #an	12 | comment@0+5 comment@6+5 number@12+2 tag@15+3
        en_US	n	error: Unknown variable n | identifier@0+1
        en_US	ne	error: Unknown variable ne | identifier@0+2
        en_US	net	error: Unknown variable net | identifier@0+3
        en_US	net 5	error: Unexpected token after the expression. | identifier@0+3 number@4+1
        en_US	net 5t	error: Unexpected token after the expression. | identifier@0+3 number@4+1 identifier@5+1
        en_US	net 5tr	error: Unexpected token after the expression. | identifier@0+3 number@4+1 identifier@5+2
        en_US	Lương 3	text | 
        en_US	Lương 30	text | 
        en_US	Lương 30t	text | 
        en_US	Lương 30tr	text | 
        en_US	lương 3	text | 
        en_US	lương 30	text | 
        en_US	lương 30t	text | 
        en_US	lương 30tr	text | 
        en_US	Lương tháng 12:	text | 
        en_US	Lương tháng 12: 3	3 | comment@0+5 comment@6+5 comment@12+2 comment@14+1 number@16+1
        en_US	Lương tháng 12: 30	30 | comment@0+5 comment@6+5 comment@12+2 comment@14+1 number@16+2
        en_US	Lương tháng 12: 30t	30 t | comment@0+5 comment@6+5 comment@12+2 comment@14+1 number@16+2 unit@18+1
        en_US	Lương tháng 12: 30tr	30,000,000 | comment@0+5 comment@6+5 comment@12+2 comment@14+1 number@16+2 number@18+2
        en_US	Lương g	text | 
        en_US	Lương gr	text | 
        en_US	Lương gro	text | 
        en_US	Lương gros	text | 
        en_US	Lương gross	text | 
        en_US	Lương n	text | 
        en_US	Lương ne	text | 
        en_US	Lương net	text | 
        en_US	lương gross l	text | 
        en_US	lương gross là	text | 
        en_US	lương gross là g	text | 
        en_US	lương gross là gì	text | 
        en_US	Lương net:	text | 
        en_US	Lương net: 2	2 | comment@0+5 comment@6+3 comment@9+1 number@11+1
        en_US	Lương net: 25	25 | comment@0+5 comment@6+3 comment@9+1 number@11+2
        en_US	Lương net: 25t	25 t | comment@0+5 comment@6+3 comment@9+1 number@11+2 unit@13+1
        en_US	Lương net: 25tr	25,000,000 | comment@0+5 comment@6+3 comment@9+1 number@11+2 number@13+2
        en_US	Lương gross:	text | 
        en_US	Lương gross: 3	3 | comment@0+5 comment@6+5 comment@11+1 number@13+1
        en_US	Lương gross: 30	30 | comment@0+5 comment@6+5 comment@11+1 number@13+2
        en_US	Lương gross: 30t	30 t | comment@0+5 comment@6+5 comment@11+1 number@13+2 unit@15+1
        en_US	Lương gross: 30tr	30,000,000 | comment@0+5 comment@6+5 comment@11+1 number@13+2 number@15+2
        en_US	g	error: Unknown variable g | identifier@0+1
        en_US	gr	error: Unknown variable gr | identifier@0+2
        en_US	gro	error: Unknown variable gro | identifier@0+3
        en_US	gros	error: Unknown variable gros | identifier@0+4
        en_US	gross	error: Unknown variable gross | identifier@0+5
        en_US	gross 3	error: Unexpected token after the expression. | identifier@0+5 number@6+1
        en_US	gross 30	error: Unexpected token after the expression. | identifier@0+5 number@6+2
        en_US	gross 30t	error: Unexpected token after the expression. | identifier@0+5 number@6+2 identifier@8+1
        en_US	gross 30tr	error: Unexpected token after the expression. | identifier@0+5 number@6+2 identifier@8+2
        en_US	net 2	error: Unexpected token after the expression. | identifier@0+3 number@4+1
        en_US	net 25	error: Unexpected token after the expression. | identifier@0+3 number@4+2
        en_US	net 25t	error: Unexpected token after the expression. | identifier@0+3 number@4+2 identifier@6+1
        en_US	net 25tr	error: Unexpected token after the expression. | identifier@0+3 number@4+2 identifier@6+2
        en_US	net 25tr 1	error: Unexpected token after the expression. | identifier@0+3 number@4+2 identifier@6+2 number@9+1
        en_US	net 25tr 1 p	error: Unexpected token after the expression. | identifier@0+3 number@4+2 identifier@6+2 number@9+1 identifier@11+1
        en_US	net 25tr 1 ph	error: Unexpected token after the expression. | identifier@0+3 number@4+2 identifier@6+2 number@9+1 identifier@11+2
        en_US	net 25tr 1 phụ	text | 
        en_US	net 25tr 1 phụ t	text | 
        en_US	net 25tr 1 phụ th	text | 
        en_US	net 25tr 1 phụ thu	text | 
        en_US	net 25tr 1 phụ thuộ	text | 
        en_US	net 25tr 1 phụ thuộc	text | 
        en_US	gross 30tr 1	error: Unexpected token after the expression. | identifier@0+5 number@6+2 identifier@8+2 number@11+1
        en_US	gross 30tr 1 p	error: Unexpected token after the expression. | identifier@0+5 number@6+2 identifier@8+2 number@11+1 identifier@13+1
        en_US	gross 30tr 1 ph	error: Unexpected token after the expression. | identifier@0+5 number@6+2 identifier@8+2 number@11+1 identifier@13+2
        en_US	gross 30tr 1 phụ	text | 
        en_US	gross 30tr 1 phụ t	text | 
        en_US	gross 30tr 1 phụ th	text | 
        en_US	gross 30tr 1 phụ thu	text | 
        en_US	gross 30tr 1 phụ thuộ	text | 
        en_US	gross 30tr 1 phụ thuộc	text | 
        en_US	2	2 | number@0+1
        en_US	2 n	error: Unknown unit n | number@0+1 unit@2+1
        en_US	2 ng	error: Unknown unit ng | number@0+1 unit@2+2
        en_US	2 ngư	error: Unknown unit ngư | number@0+1 unit@2+3
        en_US	2 ngườ	error: Unknown unit ngườ | number@0+1 unit@2+4
        en_US	2 người	error: Unknown unit người | number@0+1 unit@2+5
        en_US	2 người p	text | 
        en_US	2 người ph	text | 
        en_US	2 người phụ	text | 
        en_US	2 người phụ t	text | 
        en_US	2 người phụ th	text | 
        en_US	2 người phụ thu	text | 
        en_US	2 người phụ thuộ	text | 
        en_US	2 người phụ thuộc	text | 
        en_US	1	1 | number@0+1
        en_US	1 p	error: Unknown unit p | number@0+1 unit@2+1
        en_US	1 ph	error: Unknown unit ph | number@0+1 unit@2+2
        en_US	1 phụ	error: Unknown unit phụ | number@0+1 unit@2+3
        en_US	1 phụ t	text | 
        en_US	1 phụ th	text | 
        en_US	1 phụ thu	text | 
        en_US	1 phụ thuộ	text | 
        en_US	1 phụ thuộc	text | 
        en_US	p	error: Unknown variable p | identifier@0+1
        en_US	ph	error: Unknown variable ph | identifier@0+2
        en_US	phụ	error: Unknown variable phụ | identifier@0+3
        en_US	phụ t	text | 
        en_US	phụ th	text | 
        en_US	phụ thu	text | 
        en_US	phụ thuộ	text | 
        en_US	phụ thuộc	text | 
        en_US	phụ thuộc v	text | 
        en_US	phụ thuộc và	text | 
        en_US	phụ thuộc vào	text | 
        en_US	phụ thuộc vào l	text | 
        en_US	phụ thuộc vào lư	text | 
        en_US	phụ thuộc vào lươ	text | 
        en_US	phụ thuộc vào lươn	text | 
        en_US	phụ thuộc vào lương	text | 
        en_US	T	error: Unknown variable T | identifier@0+1
        en_US	Ti	error: Unknown variable Ti | identifier@0+2
        en_US	Tiề	error: Unknown variable Tiề | identifier@0+3
        en_US	Tiền	error: Unknown variable Tiền | identifier@0+4
        en_US	Tiền l	text | 
        en_US	Tiền lư	text | 
        en_US	Tiền lươ	text | 
        en_US	Tiền lươn	text | 
        en_US	Tiền lương	text | 
        en_US	Tiền lương 3	text | 
        en_US	Tiền lương 30	text | 
        en_US	Tiền lương 30t	text | 
        en_US	Tiền lương 30tr	text | 
        en_US	Tiền lương 30tr #	text | comment@16+1
        en_US	Tiền lương 30tr #a	30,000,000 | comment@0+4 comment@5+5 number@11+2 number@13+2 tag@16+2
        en_US	Tiền lương 30tr #an	30,000,000 | comment@0+4 comment@5+5 number@11+2 number@13+2 tag@16+3
        en_US	lương =	text | 
        en_US	lương = 3	3 | identifier@0+5 operator@6+1 number@8+1
        en_US	lương = 30	30 | identifier@0+5 operator@6+1 number@8+2
        en_US	lương = 30t	30 t | identifier@0+5 operator@6+1 number@8+2 unit@10+1
        en_US	lương = 30tr	30,000,000 | identifier@0+5 operator@6+1 number@8+2 number@10+2
        en_US	lu	error: Unknown variable lu | identifier@0+2
        en_US	luo	error: Unknown variable luo | identifier@0+3
        en_US	luon	error: Unknown variable luon | identifier@0+4
        en_US	luong	error: Unknown variable luong | identifier@0+5
        en_US	luong =	error: Expected an expression. | identifier@0+5 operator@6+1
        en_US	luong = 3	3 | identifier@0+5 operator@6+1 number@8+1
        en_US	luong = 30	30 | identifier@0+5 operator@6+1 number@8+2
        en_US	luong = 30t	30 t | identifier@0+5 operator@6+1 number@8+2 unit@10+1
        en_US	luong = 30tr	30,000,000 | identifier@0+5 operator@6+1 number@8+2 number@10+2
        en_US	lương *	text | 
        en_US	lương * 1	error: Unknown variable lương | identifier@0+5 operator@6+1 number@8+1
        en_US	lương * 12	error: Unknown variable lương | identifier@0+5 operator@6+1 number@8+2
        en_US	Lương thự	text | 
        en_US	Lương thực	text | 
        en_US	Lương thực n	text | 
        en_US	Lương thực nh	text | 
        en_US	Lương thực nhậ	text | 
        en_US	Lương thực nhận	text | 
        en_US	Lương thực nhận:	text | 
        en_US	Lương thực nhận: 2	2 | comment@0+5 comment@6+4 comment@11+4 comment@15+1 number@17+1
        en_US	Lương thực nhận: 25	25 | comment@0+5 comment@6+4 comment@11+4 comment@15+1 number@17+2
        en_US	Lương thực nhận: 25t	25 t | comment@0+5 comment@6+4 comment@11+4 comment@15+1 number@17+2 unit@19+1
        en_US	Lương thực nhận: 25tr	25,000,000 | comment@0+5 comment@6+4 comment@11+4 comment@15+1 number@17+2 number@19+2
        en_US	lương t	text | 
        en_US	lương th	text | 
        en_US	lương thự	text | 
        en_US	lương thực	text | 
        en_US	lương thực n	text | 
        en_US	lương thực nh	text | 
        en_US	lương thực nhậ	text | 
        en_US	lương thực nhận	text | 
        en_US	net =	error: Expected an expression. | identifier@0+3 operator@4+1
        en_US	net = 5	5 | identifier@0+3 operator@4+1 number@6+1
        en_US	gross =	error: Expected an expression. | identifier@0+5 operator@6+1
        en_US	gross = 1	1 | identifier@0+5 operator@6+1 number@8+1
        en_US	gross = 10	10 | identifier@0+5 operator@6+1 number@8+2
        en_US	net +	error: Expected an expression. | identifier@0+3 operator@4+1
        en_US	net + g	error: Unknown variable net | identifier@0+3 operator@4+1 identifier@6+1
        en_US	net + gr	error: Unknown variable net | identifier@0+3 operator@4+1 identifier@6+2
        en_US	net + gro	error: Unknown variable net | identifier@0+3 operator@4+1 identifier@6+3
        en_US	net + gros	error: Unknown variable net | identifier@0+3 operator@4+1 identifier@6+4
        en_US	net + gross	error: Unknown variable net | identifier@0+3 operator@4+1 identifier@6+5
        en_US	Lương net t	text | 
        en_US	Lương net th	text | 
        en_US	Lương net thá	text | 
        en_US	Lương net thán	text | 
        en_US	Lương net tháng	text | 
        en_US	Lương net tháng 1	text | 
        en_US	Lương net tháng 12	text | 
        en_US	Lương r	text | 
        en_US	Lương rò	text | 
        en_US	Lương ròn	text | 
        en_US	Lương ròng	text | 
        en_US	Lương ròng 2	text | 
        en_US	Lương ròng 25	text | 
        en_US	Lương ròng 25t	text | 
        en_US	Lương ròng 25tr	text | 
        en_US	lương c	text | 
        en_US	lương cơ	text | 
        en_US	lương cơ b	text | 
        en_US	lương cơ bả	text | 
        en_US	lương cơ bản	text | 
        en_US	lương cơ bản 3	text | 
        en_US	lương cơ bản 30	text | 
        en_US	lương cơ bản 30t	text | 
        en_US	lương cơ bản 30tr	text | 
        en_US	Lương tă	text | 
        en_US	Lương tăn	text | 
        en_US	Lương tăng	text | 
        en_US	Lương tăng 1	text | 
        en_US	Lương tăng 10	text | 
        en_US	Lương tăng 10%	text | 
        en_US	lương 30tr +	text | 
        en_US	lương 30tr + 2	text | 
        en_US	lương 30tr + 2t	text | 
        en_US	lương 30tr + 2tr	text | 
        en_US	Lương 30tr #	text | comment@11+1
        en_US	Lương 30tr #a	30,000,000 | comment@0+5 number@6+2 number@8+2 tag@11+2
        en_US	Lương 30tr #an	30,000,000 | comment@0+5 number@6+2 number@8+2 tag@11+3
        en_US	N	error: Unknown variable N | identifier@0+1
        en_US	Ne	error: Unknown variable Ne | identifier@0+2
        en_US	Net	error: Unknown variable Net | identifier@0+3
        en_US	Net w	text | 
        en_US	Net wo	text | 
        en_US	Net wor	text | 
        en_US	Net wort	text | 
        en_US	Net worth	text | 
        en_US	Net worth 2	text | 
        en_US	Net worth 2 t	text | 
        en_US	Net worth 2 tỷ	text | 
        en_US	net 5tr #	error: Unexpected token after the expression. | identifier@0+3 number@4+1 identifier@5+2 comment@8+1
        en_US	net 5tr #a	5,000,000 | comment@0+3 number@4+1 number@5+2 tag@8+2
        en_US	net 5tr #an	5,000,000 | comment@0+3 number@4+1 number@5+2 tag@8+3
        en_US	gross m	text | 
        en_US	gross ma	text | 
        en_US	gross mar	text | 
        en_US	gross marg	text | 
        en_US	gross margi	text | 
        en_US	gross margin	text | 
        en_US	gross margin 2	text | 
        en_US	gross margin 20	text | 
        en_US	gross margin 20%	text | 
        en_US	H	error: Unknown variable H | identifier@0+1
        en_US	Hợ	error: Unknown variable Hợ | identifier@0+2
        en_US	Hợp	error: Unknown variable Hợp | identifier@0+3
        en_US	Hợp đ	text | 
        en_US	Hợp đồ	text | 
        en_US	Hợp đồn	text | 
        en_US	Hợp đồng	text | 
        en_US	Hợp đồng p	text | 
        en_US	Hợp đồng ph	text | 
        en_US	Hợp đồng phụ	text | 
        en_US	Hợp đồng phụ t	text | 
        en_US	Hợp đồng phụ th	text | 
        en_US	Hợp đồng phụ thu	text | 
        en_US	Hợp đồng phụ thuộ	text | 
        en_US	Hợp đồng phụ thuộc	text | 
        en_US	Hợp đồng phụ thuộc v	text | 
        en_US	Hợp đồng phụ thuộc vù	text | 
        en_US	Hợp đồng phụ thuộc vùn	text | 
        en_US	Hợp đồng phụ thuộc vùng	text | 
        en_US	Hợp đồng phụ thuộc vùng 1	text | 
        en_US	vù	error: Unknown variable vù | identifier@0+2
        en_US	vùn	error: Unknown variable vùn | identifier@0+3
        en_US	vùng	error: Unknown variable vùng | identifier@0+4
        en_US	vùng 1	text | 
        en_US	Lương v	text | 
        en_US	Lương vù	text | 
        en_US	Lương vùn	text | 
        en_US	Lương vùng	text | 
        en_US	Lương vùng 1	text | 
        en_US	lương gross v	text | 
        en_US	lương gross vù	text | 
        en_US	lương gross vùn	text | 
        en_US	lương gross vùng	text | 
        en_US	lương gross vùng 1	text | 
        en_US	lương gross 30tr 2	text | 
        en_US	lương gross 30tr 2 n	text | 
        en_US	lương gross 30tr 2 ng	text | 
        en_US	lương gross 30tr 2 ngư	text | 
        en_US	lương gross 30tr 2 ngườ	text | 
        en_US	lương gross 30tr 2 người	text | 
        en_US	lương gross 30tr 2 người p	text | 
        en_US	lương gross 30tr 2 người ph	text | 
        en_US	lương gross 30tr 2 người phụ	text | 
        en_US	lương gross 30tr 2 người phụ t	text | 
        en_US	lương gross 30tr 2 người phụ th	text | 
        en_US	lương gross 30tr 2 người phụ thu	text | 
        en_US	lương gross 30tr 2 người phụ thuộ	text | 
        en_US	lương gross 30tr 2 người phụ thuộc	text | 
        en_US	lương gross 30tr 2 người phụ thuộc v	text | 
        en_US	lương gross 30tr 2 người phụ thuộc vù	text | 
        en_US	lương gross 30tr 2 người phụ thuộc vùn	text | 
        en_US	lương gross 30tr 2 người phụ thuộc vùng	text | 
        en_US	lương gross 30tr 2 người phụ thuộc vùng 2	text | 
        en_US	lương net 2	text | 
        en_US	lương net 25	text | 
        en_US	lương net 25t	text | 
        en_US	lương net 25tr	text | 
        en_US	lương net 25tr 1	text | 
        en_US	lương net 25tr 1 p	text | 
        en_US	lương net 25tr 1 ph	text | 
        en_US	lương net 25tr 1 phụ	text | 
        en_US	lương net 25tr 1 phụ t	text | 
        en_US	lương net 25tr 1 phụ th	text | 
        en_US	lương net 25tr 1 phụ thu	text | 
        en_US	lương net 25tr 1 phụ thuộ	text | 
        en_US	lương net 25tr 1 phụ thuộc	text | 
        en_US	lương net 25tr 1 phụ thuộc v	text | 
        en_US	lương net 25tr 1 phụ thuộc vù	text | 
        en_US	lương net 25tr 1 phụ thuộc vùn	text | 
        en_US	lương net 25tr 1 phụ thuộc vùng	text | 
        en_US	lương net 25tr 1 phụ thuộc vùng 4	text | 
        en_US	Lương thực nhận 2	text | 
        en_US	Lương thực nhận 25	text | 
        en_US	Lương thực nhận 25t	text | 
        en_US	Lương thực nhận 25tr	text | 
        en_US	Lương thực nhận 25tr 1	text | 
        en_US	Lương thực nhận 25tr 1 p	text | 
        en_US	Lương thực nhận 25tr 1 ph	text | 
        en_US	Lương thực nhận 25tr 1 phụ	text | 
        en_US	Lương thực nhận 25tr 1 phụ t	text | 
        en_US	Lương thực nhận 25tr 1 phụ th	text | 
        en_US	Lương thực nhận 25tr 1 phụ thu	text | 
        en_US	Lương thực nhận 25tr 1 phụ thuộ	text | 
        en_US	Lương thực nhận 25tr 1 phụ thuộc	text | 
        en_US	luong g	text | 
        en_US	luong gr	text | 
        en_US	luong gro	text | 
        en_US	luong gros	text | 
        en_US	luong gross	text | 
        en_US	luong gross 3	text | 
        en_US	luong gross 30	text | 
        en_US	luong gross 30 t	text | 
        en_US	luong gross 30 tr	text | 
        en_US	luong gross 30 tri	text | 
        en_US	luong gross 30 trie	text | 
        en_US	luong gross 30 trieu	text | 
        en_US	luong gross 30 trieu 1	text | 
        en_US	luong gross 30 trieu 1 n	text | 
        en_US	luong gross 30 trieu 1 ng	text | 
        en_US	luong gross 30 trieu 1 ngu	text | 
        en_US	luong gross 30 trieu 1 nguo	text | 
        en_US	luong gross 30 trieu 1 nguoi	text | 
        en_US	luong gross 30 trieu 1 nguoi p	text | 
        en_US	luong gross 30 trieu 1 nguoi ph	text | 
        en_US	luong gross 30 trieu 1 nguoi phu	text | 
        en_US	luong gross 30 trieu 1 nguoi phu t	text | 
        en_US	luong gross 30 trieu 1 nguoi phu th	text | 
        en_US	luong gross 30 trieu 1 nguoi phu thu	text | 
        en_US	luong gross 30 trieu 1 nguoi phu thuo	text | 
        en_US	luong gross 30 trieu 1 nguoi phu thuoc	text | 
        en_US	luong gross 30 trieu 1 nguoi phu thuoc v	text | 
        en_US	luong gross 30 trieu 1 nguoi phu thuoc vu	text | 
        en_US	luong gross 30 trieu 1 nguoi phu thuoc vun	text | 
        en_US	luong gross 30 trieu 1 nguoi phu thuoc vung	text | 
        en_US	luong gross 30 trieu 1 nguoi phu thuoc vung 3	text | 
        en_US	lương gross 300	text | 
        en_US	lương gross 3000	text | 
        en_US	lương gross 30000	text | 
        en_US	lương gross 300000	text | 
        en_US	lương gross 3000000	text | 
        en_US	lương gross 30000000	text | 
        en_US	lương net p	text | 
        en_US	lương net pr	text | 
        en_US	lương net pre	text | 
        en_US	lương net prev	text | 
        en_US	lương gross li	text | 
        en_US	lương gross lin	text | 
        en_US	lương gross line	text | 
        en_US	lương gross line1	text | 
        en_US	lương gross 30tr vùng 5	text | 
        en_US	lương gross 30tr vùng 5 #	text | comment@24+1
        en_US	lương gross 30tr vùng 5 #a	text | tag@24+2
        en_US	lương gross 30tr vùng 5 #an	text | tag@24+3
        en_US	Lương tháng 12: l	text | 
        en_US	Lương tháng 12: lư	text | 
        en_US	Lương tháng 12: lươ	text | 
        en_US	Lương tháng 12: lươn	text | 
        en_US	Lương tháng 12: lương	text | 
        en_US	Lương tháng 12: lương g	text | 
        en_US	Lương tháng 12: lương gr	text | 
        en_US	Lương tháng 12: lương gro	text | 
        en_US	Lương tháng 12: lương gros	text | 
        en_US	Lương tháng 12: lương gross	text | 
        en_US	Lương tháng 12: lương gross 3	text | 
        en_US	Lương tháng 12: lương gross 30	text | 
        en_US	Lương tháng 12: lương gross 30t	text | 
        en_US	Lương tháng 12: lương gross 30tr	text | 
        en_US	Lương tháng 12: lương gross 30tr v	text | 
        en_US	Lương tháng 12: lương gross 30tr vù	text | 
        en_US	Lương tháng 12: lương gross 30tr vùn	text | 
        en_US	Lương tháng 12: lương gross 30tr vùng	text | 
        en_US	Lương tháng 12: lương gross 30tr vùng 5	text | 
        en_US	lương gross 30000000 v	text | 
        en_US	lương gross 30000000 vù	text | 
        en_US	lương gross 30000000 vùn	text | 
        en_US	lương gross 30000000 vùng	text | 
        en_US	lương gross 30000000 vùng 5	text | 
        en_US	lương gross 30000000 vùng 5 b	text | 
        en_US	lương gross 30000000 vùng 5 bằ	text | 
        en_US	lương gross 30000000 vùng 5 bằn	text | 
        en_US	lương gross 30000000 vùng 5 bằng	text | 
        en_US	lương gross 30000000 vùng 5 bằng c	text | 
        en_US	lương gross 30000000 vùng 5 bằng ch	text | 
        en_US	lương gross 30000000 vùng 5 bằng chữ	text | 
        en_US	lương gross 30tr U	text | 
        en_US	lương gross 30tr US	text | 
        en_US	lương gross 30tr USD	text | 
        en_US	lương gross 30tr USD #	text | comment@21+1
        en_US	lương gross 30tr USD #a	30,000,000 USD | comment@0+5 comment@6+5 number@12+2 number@14+2 currency@17+3 tag@21+2
        en_US	lương gross 30tr USD #an	30,000,000 USD | comment@0+5 comment@6+5 number@12+2 number@14+2 currency@17+3 tag@21+3
        en_US	Lương: l	text | 
        en_US	Lương: lư	text | 
        en_US	Lương: lươ	text | 
        en_US	Lương: lươn	text | 
        en_US	Lương: lương	text | 
        en_US	Lương: lương g	text | 
        en_US	Lương: lương gr	text | 
        en_US	Lương: lương gro	text | 
        en_US	Lương: lương gros	text | 
        en_US	Lương: lương gross	text | 
        en_US	Lương: lương gross 3	text | 
        en_US	Lương: lương gross 30	text | 
        en_US	Lương: lương gross 30t	text | 
        en_US	Lương: lương gross 30tr	text | 
        en_US	Lương: lương gross 30tr U	text | 
        en_US	Lương: lương gross 30tr US	text | 
        en_US	Lương: lương gross 30tr USD	text | 
        en_US	lương gross 30 U	text | 
        en_US	lương gross 30 US	text | 
        en_US	lương gross 30 USD	text | 
        en_US	lương gross 30 USD b	text | 
        en_US	lương gross 30 USD bằ	text | 
        en_US	lương gross 30 USD bằn	text | 
        en_US	lương gross 30 USD bằng	text | 
        en_US	lương gross 30 USD bằng c	text | 
        en_US	lương gross 30 USD bằng ch	text | 
        en_US	lương gross 30 USD bằng chữ	text | 
        en_US	lương gross (-	text | 
        en_US	lương gross (-1	text | 
        en_US	lương gross (-1)	text | 
        en_US	lương gross (-1) #	text | comment@17+1
        en_US	lương gross (-1) #a	text | tag@17+2
        en_US	lương gross (-1) #an	text | tag@17+3
        en_US	lương gross (5	text | 
        en_US	lương gross (5%	text | 
        en_US	lương gross (5%)	text | 
        en_US	lương gross (5%) b	text | 
        en_US	lương gross (5%) bằ	text | 
        en_US	lương gross (5%) bằn	text | 
        en_US	lương gross (5%) bằng	text | 
        en_US	lương gross (5%) bằng c	text | 
        en_US	lương gross (5%) bằng ch	text | 
        en_US	lương gross (5%) bằng chữ	text | 
        en_US	(	error: Expected an expression. | delimiter@0+1
        en_US	(l	error: Expected a closing parenthesis. | delimiter@0+1 identifier@1+1
        en_US	(lư	text | 
        en_US	(lươ	text | 
        en_US	(lươn	text | 
        en_US	(lương	text | 
        en_US	(lương g	text | 
        en_US	(lương gr	text | 
        en_US	(lương gro	text | 
        en_US	(lương gros	text | 
        en_US	(lương gross	text | 
        en_US	(lương gross 3	text | 
        en_US	(lương gross 30	text | 
        en_US	(lương gross 30t	text | 
        en_US	(lương gross 30tr	text | 
        en_US	(lương gross 30tr v	text | 
        en_US	(lương gross 30tr vù	text | 
        en_US	(lương gross 30tr vùn	text | 
        en_US	(lương gross 30tr vùng	text | 
        en_US	(lương gross 30tr vùng 5	text | 
        en_US	(lương gross 30tr vùng 5)	text | 
        en_US	(lương gross 30tr vùng 5) đ	text | 
        en_US	(lương gross 30tr vùng 5) đề	text | 
        en_US	(lương gross 30tr vùng 5) đề x	text | 
        en_US	(lương gross 30tr vùng 5) đề xu	text | 
        en_US	(lương gross 30tr vùng 5) đề xuấ	text | 
        en_US	(lương gross 30tr vùng 5) đề xuất	text | 
        en_US	10	10 | number@0+2
        en_US	10 +	error: Expected an expression. | number@0+2 operator@3+1
        en_US	10 + (	error: Expected an expression. | number@0+2 operator@3+1 delimiter@5+1
        en_US	10 + (l	error: Expected a closing parenthesis. | number@0+2 operator@3+1 delimiter@5+1 identifier@6+1
        en_US	10 + (lư	text | 
        en_US	10 + (lươ	text | 
        en_US	10 + (lươn	text | 
        en_US	10 + (lương	text | 
        en_US	10 + (lương g	text | 
        en_US	10 + (lương gr	text | 
        en_US	10 + (lương gro	text | 
        en_US	10 + (lương gros	text | 
        en_US	10 + (lương gross	text | 
        en_US	10 + (lương gross 3	text | 
        en_US	10 + (lương gross 30	text | 
        en_US	10 + (lương gross 30t	text | 
        en_US	10 + (lương gross 30tr	text | 
        en_US	10 + (lương gross 30tr v	text | 
        en_US	10 + (lương gross 30tr vù	text | 
        en_US	10 + (lương gross 30tr vùn	text | 
        en_US	10 + (lương gross 30tr vùng	text | 
        en_US	10 + (lương gross 30tr vùng 5	text | 
        en_US	10 + (lương gross 30tr vùng 5)	text | 
        en_US	10 + (lương gross 30tr vùng 5) =	text | 
        en_US	10 + (lương gross 30tr vùng 5) = 0	text | 
        en_US	vay (lương gross 30tr vùng 5)	text | 
        en_US	vay (lương gross 30tr vùng 5) 1	text | 
        en_US	vay (lương gross 30tr vùng 5) 10	text | 
        en_US	vay (lương gross 30tr vùng 5) 10%	text | 
        en_US	vay (lương gross 30tr vùng 5) 10%/	text | 
        en_US	vay (lương gross 30tr vùng 5) 10%/n	text | 
        en_US	vay (lương gross 30tr vùng 5) 10%/nă	text | 
        en_US	vay (lương gross 30tr vùng 5) 10%/năm	text | 
        en_US	vay (lương gross 30tr vùng 5) 10%/năm 1	text | 
        en_US	vay (lương gross 30tr vùng 5) 10%/năm 1 n	text | 
        en_US	vay (lương gross 30tr vùng 5) 10%/năm 1 nă	text | 
        en_US	vay (lương gross 30tr vùng 5) 10%/năm 1 năm	text | 
        en_US	vay (lương gross 30tr vùng 5 +	text | 
        en_US	vay (lương gross 30tr vùng 5 +)	text | 
        en_US	vay (lương gross 30tr vùng 5 +) 1	text | 
        en_US	vay (lương gross 30tr vùng 5 +) 10	text | 
        en_US	vay (lương gross 30tr vùng 5 +) 10%	text | 
        en_US	vay (lương gross 30tr vùng 5 +) 10%/	text | 
        en_US	vay (lương gross 30tr vùng 5 +) 10%/n	text | 
        en_US	vay (lương gross 30tr vùng 5 +) 10%/nă	text | 
        en_US	vay (lương gross 30tr vùng 5 +) 10%/năm	text | 
        en_US	vay (lương gross 30tr vùng 5 +) 10%/năm 1	text | 
        en_US	vay (lương gross 30tr vùng 5 +) 10%/năm 1 n	text | 
        en_US	vay (lương gross 30tr vùng 5 +) 10%/năm 1 nă	text | 
        en_US	vay (lương gross 30tr vùng 5 +) 10%/năm 1 năm	text | 
        en_US	lương gross 30tr 1	text | 
        en_US	lương gross 30tr 1,	text | 
        en_US	lương gross 30tr 1,5	text | 
        en_US	lương gross 30tr 1,5 p	text | 
        en_US	lương gross 30tr 1,5 ph	text | 
        en_US	lương gross 30tr 1,5 phụ	text | 
        en_US	lương gross 30tr 1,5 phụ t	text | 
        en_US	lương gross 30tr 1,5 phụ th	text | 
        en_US	lương gross 30tr 1,5 phụ thu	text | 
        en_US	lương gross 30tr 1,5 phụ thuộ	text | 
        en_US	lương gross 30tr 1,5 phụ thuộc	text | 
        en_US	lương gross 30tr 1,5 phụ thuộc #	text | comment@31+1
        en_US	lương gross 30tr 1,5 phụ thuộc #a	text | tag@31+2
        en_US	lương gross 30tr 1,5 phụ thuộc #an	text | tag@31+3
        en_US	(lương gross 30tr)	text | 
        en_US	(lương gross 30tr) đ	text | 
        en_US	(lương gross 30tr) đề	text | 
        en_US	(lương gross 30tr) đề x	text | 
        en_US	(lương gross 30tr) đề xu	text | 
        en_US	(lương gross 30tr) đề xuấ	text | 
        en_US	(lương gross 30tr) đề xuất	text | 
        en_US	vay (v	text | 
        en_US	vay (va	text | 
        en_US	vay (vay	text | 
        en_US	vay (vay (	text | 
        en_US	vay (vay (5	text | 
        en_US	vay (vay (50	text | 
        en_US	vay (vay (500	text | 
        en_US	vay (vay (5000	text | 
        en_US	vay (vay (50000	text | 
        en_US	vay (vay (500000	text | 
        en_US	vay (vay (5000000	text | 
        en_US	vay (vay (50000000	text | 
        en_US	vay (vay (500000000	text | 
        en_US	vay (vay (500000000)	text | 
        en_US	vay (vay (500000000) 0	text | 
        en_US	vay (vay (500000000) 0%	text | 
        en_US	vay (vay (500000000) 0%/	text | 
        en_US	vay (vay (500000000) 0%/n	text | 
        en_US	vay (vay (500000000) 0%/nă	text | 
        en_US	vay (vay (500000000) 0%/năm	text | 
        en_US	vay (vay (500000000) 0%/năm 1	text | 
        en_US	vay (vay (500000000) 0%/năm 1 n	text | 
        en_US	vay (vay (500000000) 0%/năm 1 nă	text | 
        en_US	vay (vay (500000000) 0%/năm 1 năm	text | 
        en_US	vay (vay (500000000) 0%/năm 1 năm)	text | 
        en_US	vay (vay (500000000) 0%/năm 1 năm) 0	text | 
        en_US	vay (vay (500000000) 0%/năm 1 năm) 0%	text | 
        en_US	vay (vay (500000000) 0%/năm 1 năm) 0%/	text | 
        en_US	vay (vay (500000000) 0%/năm 1 năm) 0%/n	text | 
        en_US	vay (vay (500000000) 0%/năm 1 năm) 0%/nă	text | 
        en_US	vay (vay (500000000) 0%/năm 1 năm) 0%/năm	text | 
        en_US	vay (vay (500000000) 0%/năm 1 năm) 0%/năm 1	text | 
        en_US	vay (vay (500000000) 0%/năm 1 năm) 0%/năm 1 n	text | 
        en_US	vay (vay (500000000) 0%/năm 1 năm) 0%/năm 1 nă	text | 
        en_US	vay (vay (500000000) 0%/năm 1 năm) 0%/năm 1 năm	3,472,222.22 | keyword@0+3 delimiter@4+1 keyword@5+3 delimiter@9+1 number@10+9 delimiter@19+1 number@21+1 operator@22+1 operator@23+1 unit@24+3 number@28+1 unit@30+3 delimiter@33+1 number@35+1 operator@36+1 operator@37+1 unit@38+3 number@42+1 unit@44+3
        vi_VN	lương gross (1	text | 
        vi_VN	lương gross (1 /	text | 
        vi_VN	lương gross (1 / 0	text | 
        vi_VN	lương gross (1 / 0)	text | 
        vi_VN	lương gross (1 / 0) #	text | comment@20+1
        vi_VN	lương gross (1 / 0) #a	text | tag@20+2
        vi_VN	lương gross (1 / 0) #an	text | tag@20+3
        vi_VN	Lương: lương gross (	text | 
        vi_VN	Lương: lương gross (1	text | 
        vi_VN	Lương: lương gross (1 /	text | 
        vi_VN	Lương: lương gross (1 / 0	text | 
        vi_VN	Lương: lương gross (1 / 0)	text | 
        vi_VN	lương gross (1 / 0) b	text | 
        vi_VN	lương gross (1 / 0) bằ	text | 
        vi_VN	lương gross (1 / 0) bằn	text | 
        vi_VN	lương gross (1 / 0) bằng	text | 
        vi_VN	lương gross (1 / 0) bằng c	text | 
        vi_VN	lương gross (1 / 0) bằng ch	text | 
        vi_VN	lương gross (1 / 0) bằng chữ	text | 
        vi_VN	lương net prev #	text | comment@15+1
        vi_VN	lương net prev #a	text | tag@15+2
        vi_VN	lương net prev #an	text | tag@15+3
        vi_VN	lương gross a	text | 
        vi_VN	lương gross ab	text | 
        vi_VN	lương gross abc	text | 
        vi_VN	lương gross abc #	text | comment@16+1
        vi_VN	lương gross abc #a	text | tag@16+2
        vi_VN	lương gross abc #an	text | tag@16+3
        vi_VN	lương gross 30tr - 1	text | 
        vi_VN	lương gross 30tr - 1t	text | 
        vi_VN	lương gross 30tr - 1tr	text | 
        vi_VN	lương gross 30tr - 1tr #	text | comment@23+1
        vi_VN	lương gross 30tr - 1tr #a	29.000.000 | comment@0+5 comment@6+5 number@12+2 number@14+2 operator@17+1 number@19+1 number@20+2 tag@23+2
        vi_VN	lương gross 30tr - 1tr #an	29.000.000 | comment@0+5 comment@6+5 number@12+2 number@14+2 operator@17+1 number@19+1 number@20+2 tag@23+3
        vi_VN	Lương: lương n	text | 
        vi_VN	Lương: lương ne	text | 
        vi_VN	Lương: lương net	text | 
        vi_VN	Lương: lương net p	text | 
        vi_VN	Lương: lương net pr	text | 
        vi_VN	Lương: lương net pre	text | 
        vi_VN	Lương: lương net prev	text | 
        vi_VN	lương net prev b	text | 
        vi_VN	lương net prev bằ	text | 
        vi_VN	lương net prev bằn	text | 
        vi_VN	lương net prev bằng	text | 
        vi_VN	lương net prev bằng c	text | 
        vi_VN	lương net prev bằng ch	text | 
        vi_VN	lương net prev bằng chữ	text | 
        en_US	lương gross (1	text | 
        en_US	lương gross (1 /	text | 
        en_US	lương gross (1 / 0	text | 
        en_US	lương gross (1 / 0)	text | 
        en_US	lương gross (1 / 0) #	text | comment@20+1
        en_US	lương gross (1 / 0) #a	text | tag@20+2
        en_US	lương gross (1 / 0) #an	text | tag@20+3
        en_US	Lương: lương gross (	text | 
        en_US	Lương: lương gross (1	text | 
        en_US	Lương: lương gross (1 /	text | 
        en_US	Lương: lương gross (1 / 0	text | 
        en_US	Lương: lương gross (1 / 0)	text | 
        en_US	lương gross (1 / 0) b	text | 
        en_US	lương gross (1 / 0) bằ	text | 
        en_US	lương gross (1 / 0) bằn	text | 
        en_US	lương gross (1 / 0) bằng	text | 
        en_US	lương gross (1 / 0) bằng c	text | 
        en_US	lương gross (1 / 0) bằng ch	text | 
        en_US	lương gross (1 / 0) bằng chữ	text | 
        en_US	lương net prev #	text | comment@15+1
        en_US	lương net prev #a	text | tag@15+2
        en_US	lương net prev #an	text | tag@15+3
        en_US	lương gross a	text | 
        en_US	lương gross ab	text | 
        en_US	lương gross abc	text | 
        en_US	lương gross abc #	text | comment@16+1
        en_US	lương gross abc #a	text | tag@16+2
        en_US	lương gross abc #an	text | tag@16+3
        en_US	lương gross 30tr - 1	text | 
        en_US	lương gross 30tr - 1t	text | 
        en_US	lương gross 30tr - 1tr	text | 
        en_US	lương gross 30tr - 1tr #	text | comment@23+1
        en_US	lương gross 30tr - 1tr #a	29,000,000 | comment@0+5 comment@6+5 number@12+2 number@14+2 operator@17+1 number@19+1 number@20+2 tag@23+2
        en_US	lương gross 30tr - 1tr #an	29,000,000 | comment@0+5 comment@6+5 number@12+2 number@14+2 operator@17+1 number@19+1 number@20+2 tag@23+3
        en_US	Lương: lương n	text | 
        en_US	Lương: lương ne	text | 
        en_US	Lương: lương net	text | 
        en_US	Lương: lương net p	text | 
        en_US	Lương: lương net pr	text | 
        en_US	Lương: lương net pre	text | 
        en_US	Lương: lương net prev	text | 
        en_US	lương net prev b	text | 
        en_US	lương net prev bằ	text | 
        en_US	lương net prev bằn	text | 
        en_US	lương net prev bằng	text | 
        en_US	lương net prev bằng c	text | 
        en_US	lương net prev bằng ch	text | 
        en_US	lương net prev bằng chữ	text | 
        """

    static var rows: [(locale: String, line: String, signature: String)] {
        tsv.split(separator: "\n").map { row in
            let fields = row.split(separator: "\t", maxSplits: 2, omittingEmptySubsequences: false).map(String.init)
            return (fields[0], fields[1], fields[2])
        }
    }
}
