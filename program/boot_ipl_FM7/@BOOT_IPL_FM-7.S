;2026.12.10 fm7-sd-patches: SDIR starts the chosen file (RUN"" for BASIC, LOADM"",,R for
;           machine code; other files are only selected, as before), unless FM7SD.TXT has
;           AUTORUN=OFF (asked with 5Bh GETCONFIG; original firmware: always on).
;           Shorter error messages; same code shared by SETL/SETS, SDON/CMT and the
;           messages, tables for the new words, the dispatch and the errors (smaller).
;           Operands below $0100 written with < (direct page), as the original binary.
;2023.2.11 リロケータブルに修正
;2023.2.12 リロケータブル修正直し切れていなかった
;
			ORG		$0790
		
FILENO		EQU		$00BF	;ファイル番号
READ1		EQU		$00D2	;汎用読み込みルーチン
READ0		EQU		$00D8	;汎用読み込みルーチン、ポインタ移動無し
TXTPTR		EQU		$00D9	;text pointer of the interpreter (current character)
BIOSV		EQU		$00DE	;BIOSジャンプルーチン
EXTNUM		EQU		$0203	;拡張予約語の数
EXTTBL		EQU		$0204	;拡張予約語の綴りテーブルの先頭アドレス
EXTTRN		EQU		$0210	;Syntax Errorのアドレス
LBUF		EQU		$053F	;数値->文字列変換における文字列バッファ(ファイル名受信バッファとして使用)
ERRENT		EQU		$92A0	;Syntax Errorエントリ
GETSTR		EQU		$98F1	;文字列実効番地読み出し
AZLCNV		EQU		$C495	;英小文字->大文字変換ルーチン
LOUT1		EQU		$D90F	;文字列出力ルーチン
INPUT1		EQU		$DB54	;キーボード1Byte入力ルーチン
RETADD		EQU		$FBFA	;本来のBIOSジャンプルーチンエントリ
SNDBYTE		EQU		$FE05	;(BOOTROM)Arduinoへ1Byte送信
RCVBYTE		EQU		$FE08	;(BOOTROM)Arduinoから1Byte受信
MOTOR		EQU		$FE0B	;(BOOTROM)BIOS[01]モーター制御
WRITE1BYTE	EQU		$FE0E	;(BOOTROM)BIOS[02]SD-CARDへ1Byte書き込み
READ1BYTE	EQU		$FE11	;(BOOTROM)BIOS[03]SD-CARDから1Byte読み込み
*
START	
* 拡張コマンドテーブルを#NEWTBLにコピーして拡張コマンド「SDIR」「SETL」「SETS」「SDON」「CMT」を追加
* (fm7-sd-patches: the new words are copied from CMDS)
		LDA		EXTNUM		;拡張コマンド数
		TFR		A,B			;B <- 拡張コマンド数
		ADDA	#5			;拡張コマンド数+5
		STA		EXTNUM
		LDX		EXTTBL		;X <- 旧拡張コマンドTBLアドレス
		LEAU	NEWTBL,PCR	;U <- 新拡張コマンドTBLアドレス
		STU		EXTTBL		;拡張コマンドTBLポインタ <- 新拡張コマンドTBLアドレス
*
COPY	LDA		,X+			;拡張コマンドTBLをコピー
		STA		,U+
		BPL		COPY		;BIT7が1になるまでループ
		DECB				;カウンタ-1
		BNE		COPY		;カウンタが0になるまでループ
*
		LEAX	CMDS,PCR	;「SDIR」「SETL」「SETS」「SDON」「CMT」と$00を追加
COPY2	LDA		,X+
		STA		,U+
		BNE		COPY2

		LEAX	NEWTRN,PCR		;追加コマンド判定ルーチンアドレス
		STX		EXTTRN		;拡張コマンド判定後のジャンプ先アドレスポインタを追加コマンド判定ルーチンアドレスに書き換え

*BIOS CWRITE CREADフック, then「FM-7_SD READY OK!」を表示してBASICへ戻る
BIOSF	LEAX	BIOSR,PCR
		LEAU	MSG1,PCR
		LBRA	HOOK

CMDS	FCC		/SDI/
		FCB		'R+$80
		FCC		/SET/
		FCB		'L+$80
		FCC		/SET/
		FCB		'S+$80
		FCC		/SDO/
		FCB		'N+$80
		FCC		/CM/
		FCB		'T+$80,$00
*
ERR02	JMP		ERRENT

*追加コマンド判定ルーチン (fm7-sd-patches: jump table, tokens $F4-$F8)
NEWTRN	CMPA	#$F4
		BLO		ERR02		;どれでもなければエラー
		CMPA	#$F8
		BHI		ERR02
		SUBA	#$F4
		LSLA
		PSHS	A
		JSR		<READ1		;入力コマンド解釈ポインタ+1
		PULS	B
		LEAX	JTBL,PCR
		LDD		B,X
		JMP		D,X
JTBL	FDB		SDIR_PRG-JTBL,SETL_PRG-JTBL,SETS_PRG-JTBL,SDON_PRG-JTBL,CMT_PRG-JTBL
*
*「SDIR」処理
SDIR_PRG
		LDA		#$52
		JSR		SNDBYTE		;Aレジスタのコマンドコードを送信
		JSR		RCVBYTE		;状態取得(00H=OK)
		TSTA
		LBNE	ERRC

		JSR		<READ0		;SDIRの次に文字列があるか?
		BNE		SDIR1		;あればSDIR1へ
		CLRA
		JSR		SNDBYTE		;継続指示
		LDA		#$01
		JSR		SNDBYTE		;なければ送信文字列数1文字として終了コード送信へ
		BRA		SDIR3
SDIR1	CMPA	#$22		;次の文字がダブルコーテーションでなかったらエラー
		LBNE	ERRNAME
		CLRA
		JSR		SNDBYTE		;継続指示
		JSR		GETSTR		;文字列取得
		PSHS	B
		PULS	A
		INCA
		JSR		SNDBYTE		;文字列数を送信
SDIR2	LDA		,X+
		JSR		AZLCNV		;文字列を1文字取得して大文字に変換
		JSR		SNDBYTE		;送信
		DECB
		BNE		SDIR2

SDIR3	CLRA
		JSR		SNDBYTE		;文字列送信終了コード送信

		JSR		RCVBYTE		;状態取得(00H=OK)
		TSTA
		LBNE	ERRC		;エラー処理へ
		
		CLR		<FILENO
DL1		LDY		#LBUF		;Arduinoから送られてくる文字列を#LBUFへ格納
DL2		JSR		RCVBYTE
		TSTA
		BEQ		DL3			;$00を受信するまでを一行とする
		CMPA	#$FF
		BEQ		DL4			;$FFを受信したら終了
		CMPA	#$FD
		BEQ		DL9			;$FD受信で文字列を取得してSETLしたことを表示
		CMPA	#$FE
		BEQ		DL5			;$FEを受信したら一時停止して一文字入力待ち
		STA		,Y+
		BRA		DL2
		
DL3
		LDA		#$0D		;$00を受信したら一行分を表示して改行
		STA		,Y+
		LDA		#$0A
		STA		,Y+
		
		CLRA
		STA		,Y+
		LDX		#LBUF
		JSR		LOUT1
DL33	BRA		DL1

DL4		JSR		RCVBYTE		;状態取得(00H=OK)して終了
		RTS

DL9		LDY		#LBUF		;文字列を取得してSETLしたことを表示
DL91	JSR		RCVBYTE		;#LBUFへ文字列格納
		STA		,Y+
		TSTA				;$00を受信するまで受信処理
		BNE		DL91
		LDX		#LBUF
		JSR		LOUT1
		LEAX	MSG3,PCR
		JSR		LOUT1		;SETLしたことを表示
		JSR		RCVBYTE		;状態取得読み飛ばし
		JSR		RCVBYTE		;状態取得読み飛ばし
		LBRA	AUTO		;start the chosen file
		
DL5		LEAX	MSGKEY,PCR		;一時停止して一文字入力待ち
		JSR		LOUT1		;HIT ANT KEY表示
DL6		JSR		INPUT1
		CMPA	#$1B
		BEQ		DL7			;ESCで打ち切り
		CMPA	#$30		;数字0～9ならそのままArduinoへ送信してSETL処理へ
		BLO		DL61
		CMPA	#$3A
		BLO		DL8			
DL61	CMPA	#$42
		BEQ		DL8			;「B」で前ページ
		CMPA	#$62
		BEQ		DL62		;「b」で前ページ
		CLRA
		BRA		DL8			;それ以外で継続
DL62	LDA		#$42		;b->B
		BRA		DL8
DL7		LDA		#$FF
DL8		JSR		SNDBYTE
		BRA		DL2
		
SDIR99	RTS

ERRNAME	PSHS	A
		LDA		#$FF
		JSR		SNDBYTE		;打ち切り指示
		PULS	A
		TSTA				;$00ならポインタを進めない SETL SETSのみはERROR
		BEQ		ERRNM2
ERRNM1	JSR		<READ1		;入力コマンド解釈ポインタ+1
		TSTA
		BNE		ERRNM1
ERRNM2	LDA		#$F5		;NOT DOUBLE QUOTATION表示
		LBRA	ERRC

*「SETL」「SETS」処理 (fm7-sd-patches: one routine, U = message, on the stack)
SETL_PRG
		LEAU	MSG3,PCR	;LOAD FILE SET OK!
		LDA		#$53
		BRA		SETX
SETS_PRG
		LEAU	MSG4,PCR	;SAVE FILE SET OK!
		LDA		#$54
SETX	PSHS	U
		JSR		SNDBYTE		;Aレジスタのコマンドコードを送信
		JSR		RCVBYTE		;状態取得(00H=OK)
		TSTA
		BNE		SETXE
		JSR		<READ0
		CMPA	#$22		;次の文字がダブルコーテーションでなかったらエラー
		BNE		SETXN
		CLRA
		JSR		SNDBYTE		;継続指示
		JSR		GETSTR		;文字列取得
		PSHS	B
		PULS	A
		INCA
		JSR		SNDBYTE		;文字列数送信

SETX1
		LDA		,X+			;文字列送信
		JSR		SNDBYTE
		DECB
		BNE		SETX1
		CLRA
		JSR		SNDBYTE

		JSR		RCVBYTE		;状態取得(00H=OK)
		TSTA
		BNE		SETXE
		PULS	X			;LOAD/SAVE FILE SET OK!表示
		BRA		PMSG
SETXN	LEAS	2,S
		BRA		ERRNAME
SETXE	LEAS	2,S
		BRA		ERRC

*「SDON」処理: BIOS CWRITE CREADフック (CMTコマンドで戻したときにSDへ再度変更する)
SDON_PRG
		LEAX	BIOSR,PCR
		LEAU	MSG5,PCR	;SD ON OK!
		BRA		HOOK

*「CMT」処理: 変更したBIOSフックを元にもどしてCMTを有効にする
CMT_PRG
		LDX		#$F17D		;BIOS通常処理
		LEAU	MSG6,PCR	;CMT ON OK!
HOOK	STX		<BIOSV+1	;($DF) <- BIOS hook
		TFR		U,X
PMSG	CLR		<FILENO		;($00BF) <- 0 画面出力へ設定
		JMP		LOUT1		;message X, then back to BASIC

*error A: message of ERRTBL (fm7-sd-patches: table instead of a chain of compares)
ERRC	LEAX	ERRTBL,PCR
ERRC1	LDB		,X+			;error code, 0 = end of the table
		BEQ		PMSG		;any other code: ERROR
		PSHS	B
		CMPA	,S+
		BEQ		PMSG
ERRC2	LDB		,X+			;skip the message
		BNE		ERRC2
		BRA		ERRC1

*SDIR: start the chosen file. The file is open from its start: read its tape header
*(leader $FF..., then 01 3C 00 14, name 8, file type), open it again with $53 (SETL, which
*also picks the FAST= mode of FM7SD.TXT) and continue the line with RUN"" (type 0) or LOADM"",,R
*(type 2); data files are only reopened, other files stay selected as before.
AUTO	LDA		#$5B		;GETCONFIG (firmware of fm7-sd-patches): AUTORUN=OFF in FM7SD.TXT?
		JSR		SNDBYTE
		JSR		RCVBYTE		;0, or $F4 with the original firmware: AUTORUN on
		TSTA
		BNE		AUTO0
		JSR		RCVBYTE		;options, bit 2 = AUTORUN
		BITA	#$04
		BEQ		AUTO8		;off: only selected
AUTO0	LDX		#4096		;bytes looked at: tape noise can come before the leader
AUTON	CLRB				;B = 0: no leader byte just before
AUTOS	LEAX	-1,X
		BEQ		AUTOX		;no tape header in the first 4 KB
		BSR		GETB
		CMPA	#$FF		;leader
		BEQ		AUTOF
		CMPA	#$01		;block start, after the leader
		BNE		AUTON
		TSTB
		BEQ		AUTOS
		LEAY	HDR,PCR
		LDB		#3
AUTOH	BSR		GETB		;3C 00 14
		CMPA	,Y+
		BNE		AUTON
		DECB
		BNE		AUTOH
		LDB		#9			;name, file type
AUTO1	BSR		GETB
		DECB
		BNE		AUTO1
		BRA		AUTO9
AUTOF	LDB		#1
		BRA		AUTOS
GETB	LDA		#$56		;LOAD1BYTE
		JSR		SNDBYTE
		JSR		RCVBYTE
		TSTA
		BNE		GETBE		;end of file
		JMP		RCVBYTE
GETBE	LEAS	2,S
AUTOX
AUTO8	RTS				;not a tape file, or AUTORUN=OFF: only selected (as before)
AUTO9	PSHS	A			;file type
		LDX		#LBUF		;name received from SDIR, ended by $0A
		CLRB
AUTO2	LDA		B,X
		BEQ		AUTO3
		CMPA	#$0A
		BEQ		AUTO3
		INCB
		BRA		AUTO2
AUTO3	CMPB	#5			;drop ".BIM" (names up to 32 characters + ".BIM")
		BLO		AUTO4
		ABX
		LDD		-4,X
		CMPD	#$2E42		;".B"
		BNE		AUTO35
		LDD		-2,X
		CMPD	#$494D		;"IM"
		BNE		AUTO35
		LEAX	-4,X
AUTO35	TFR		X,D
		SUBD	#LBUF
AUTO4	LDA		#$53		;LOADFILEOPEN
		JSR		SNDBYTE
		JSR		RCVBYTE
		TSTA
		BNE		AUTOE
		JSR		SNDBYTE		;A = 0: go on
		TFR		B,A
		INCA
		JSR		SNDBYTE		;characters + terminator
		LDX		#LBUF
AUTO5	LDA		,X+
		JSR		SNDBYTE
		DECB
		BNE		AUTO5
		CLRA
		JSR		SNDBYTE
		JSR		RCVBYTE
		TSTA
		BNE		AUTOE
		PULS	A
		LEAX	RUNCMD,PCR
		TSTA
		BEQ		AUTO6
		LEAX	LDMCMD,PCR
		CMPA	#2
		BNE		AUTO7
AUTO6	STX		<TXTPTR		;the line goes on with the command
AUTO7	RTS
AUTOE	LEAS	1,S
		LBRA	ERRC

HDR		FCB		$3C,$00,$14				;tape header block: type 0, 20 bytes
RUNCMD	FCB		$3A,$88,$22,$22,$00			;:RUN""
LDMCMD	FCB		$3A,$AB,$4D,$22,$22,$2C,$2C,$52,$00	;:LOADM"",,R

*BIOS CWRITE CREADフック
BIOSR	PSHS	U,Y,X,DP,D,CC
		LDB		,X				;B <- RQNO
		CMPB	#1
		BEQ		BIOSR1
		CMPB	#2				;RQNOが2なら1Byte書出し処理へ
		BEQ		BIOSR2
		CMPB	#3				;RQNOが3なら1Byte読み込み処理へ
		BEQ		BIOSR3
		PULS	CC,D,DP,X,Y,U
		JMP		[RETADD]		;以外なら本来のBIOS処理継続

BIOSR1	JMP		MOTOR
BIOSR2	JMP		WRITE1BYTE
BIOSR3	JMP		READ1BYTE

MSG1	FCC		/FM-7_SD READY OK!/
		FCB		$0D,$0A,$00

MSG3	FCC		/LOAD FILE SET OK!/
		FCB		$0D,$0A,$00

MSG4	FCC		/SAVE FILE SET OK!/
		FCB		$0D,$0A,$00

MSG5	FCC		/SD ON OK!/
		FCB		$0D,$0A,$00

MSG6	FCC		/CMT ON OK!/
		FCB		$0D,$0A,$00

MSGKEY	FCC		/SELECT:0-9 NEXT:ANY BACK:B BREAK:ESC/
		FCB		$0D,$0A,$00

*error code, message; 0 ends the table, then the message for any other code
ERRTBL	FCB		$F0
		FCC		/SD ERROR/
		FCB		$0D,$0A,$00
		FCB		$F1
		FCC		/NOT FOUND/
		FCB		$0D,$0A,$00
		FCB		$F2
		FCC		/OPEN ERROR/
		FCB		$0D,$0A,$00
		FCB		$F4
		FCC		/CMD ERROR/
		FCB		$0D,$0A,$00
		FCB		$F5
		FCC		/MISSING "/
		FCB		$0D,$0A,$00
		FCB		0
		FCC		/ERROR/
		FCB		$0D,$0A,$00

*新拡張コマンドTBL
NEWTBL	RMB		64

		END
