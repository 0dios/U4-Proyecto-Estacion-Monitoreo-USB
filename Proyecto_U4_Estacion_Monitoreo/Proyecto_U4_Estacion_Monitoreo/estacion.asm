INCLUDE Irvine32.inc

GetLogicalDrives PROTO STDCALL ; Se obtiene la informacion de los discos conectados

; procedimientos propios
MostrarEstado PROTO color:DWORD, mensaje:DWORD  
Agregar PROTO texto:DWORD

TAM_ENTRADA = 4096 ; los bytes maximos que se van a leer de cada archivo

.data
;configuracion que manda main.c
filaEstado BYTE ? ; El renglon donde se escribiran todos los mensajes
revisionMs DWORD ? ; cada cuantos milisegundos se revisan las unidades

;Mensajes de la consola
msgEsperando BYTE "Esperando memoria USB...", 0
msgDetectada BYTE "USB detectada: ", 0
msgLeyendo BYTE "Leyendo archivo...", 0
msgLectura BYTE "Lectura ", 0
msgDosPuntos BYTE ": ", 0
msgGrados BYTE " C", 0
msgTerminado BYTE "Proceso terminado. Puede retirar la USB.", 0
msgErrorAbrir BYTE "Error al abrir lecturas.csv", 0
msgErrorLeer BYTE "Error al leer lecturas.csv", 0
msgErrorEscribir BYTE "Error al escribir resultados.csv", 0
espacios BYTE 79 DUP(' '), 0 ; sirve para borrar el renglon del estado

;Rutas para la usb. La X cambia segun la letra del la usb
rutaIni BYTE "X:\sensor.ini", 0
rutaLecturas BYTE "X:\lecturas.csv", 0
rutaResultados BYTE "X:\resultados.csv", 0

;para armar el archivo de resultados.csv
encabezado BYTE "sitio,numero,temperatura_c", 13, 10, 0
coma BYTE ",", 0
saltoLinea BYTE 13, 10, 0

mascaraAnterior DWORD ? ;unidades que hubo en la revision pasada
mascaraActual DWORD ? ; unidades que hay en la revision actual
nuevas DWORD ?;solo las unidades que acaban de aparecer
letra BYTE ? ;La letra que se esta revisando
bitUnidad DWORD ?; bit de esa letra

;Los datos de sensor.ini
sitio BYTE 41 DUP(0);nombre del sitio
intervalo DWORD ? ;milisegundos entre lecturas

;los datos de los archivos
handleIni DWORD ?; numero de windows que le da a cada archivo abierto
handleLecturas DWORD ?
handleResultados DWORD ?
bytesLeidos DWORD ? ;cuantos bytes dio readFile
bytesEscritos DWORD ?;cuantos bytes guardo writeFile
finDatos DWORD ?;direccion donde terminan los bytes leidos
bufferEntrada BYTE TAM_ENTRADA DUP(?)

;lecturas
temperatura BYTE 21 DUP(0)
numero DWORD ?; numero de la lectura
numTexto BYTE 11 DUP(0) ;numero convertido a texto
inicioNumero DWORD ?; donde empieza el texto dentro de numTexto

;lo que se guardara en resultados.csv
bufferSalida BYTE 65536 DUP(?)
largoSalida DWORD ?; cuantos bytes lleva bufferSalida

.code
;recibe dos valores de C
EstacionMonitoreo PROC PUBLIC fila:DWORD, revision:DWORD; public para que main.c lo pueda llamar
	; se guarda lo que mando c
	mov eax, fila
	mov filaEstado, al
	mov eax, revision
	mov revisionMs, eax

	; se ven las unidades que ya estan conectadas. Estas no cuentan como unidades nuevas
	INVOKE GetLogicalDrives
	mov mascaraAnterior, eax

; Etapa 1 Esperar
Esperar:
	INVOKE MostrarEstado, lightGray + (black*16), OFFSET msgEsperando

Revisar:
	mov eax, revisionMs
	call Delay ;Se pausa para no revisar sin descanso

	INVOKE GetLogicalDrives; se pone en eax el bit prendido por cada unidad de disco
	mov mascaraActual, eax

	;Las nuevas unidades son bits que antes eran 0 y ahora son 1
	mov ebx, mascaraAnterior
	not ebx
	and eax, ebx
	mov nuevas, eax

	mov eax, mascaraActual;lo actual sera lo anterior en la siguiente vuelta
	mov mascaraAnterior, eax

	cmp nuevas, 0
	je Revisar;seguir esperando por que no aparecio ninguna unidad 

;Etapa 2 Detectar la memoria
	mov letra, 'A'
	mov bitUnidad, 1

RevisarLetra:
	test nuevas, 1
	jz SiguienteLetra;Si esta letra no es nueva

	;Se pone la letra en las rutas para que coincidan
	mov al, letra
	mov rutaIni, al
	mov rutaLecturas, al
	mov rutaResultados, al

	call LeerPerfil;da eax = 1 si la unidad tiene sensor.ini valido
	cmp eax, 1
	je Detectada

SiguienteLetra:
	shr nuevas, 1
	shl bitUnidad, 1
	inc letra
	cmp letra, 'Z'
	jbe RevisarLetra
	jmp Revisar ;seguir esperando

Detectada:
	;Se llama al procedimiento para mostrar el estado de Detectado con sus parametros
	INVOKE MostrarEstado, cyan + (black*16), OFFSET msgDetectada
	mov edx, OFFSET sitio
	call WriteString
	mov eax, intervalo
	call Delay

;Etapa 3 Abrir el archivo
	;Se llama al procedimiento para mostrar el estado de Leyendo con sus parametros
	INVOKE MostrarEstado, white + (blue*16), OFFSET msgLeyendo

	;Se abre el archivo, ruta(lecturas.csv), Solo para leer, Ningun programa puede abrirlo mientras, Seguridad por defecto, abrirlo solo si existe, Archivo normal, plantilla no se usa
	INVOKE CreateFile, OFFSET rutaLecturas, GENERIC_READ, DO_NOT_SHARE, NULL, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, 0
	cmp eax, INVALID_HANDLE_VALUE
	je ErrorAbrir ; no existe o no se puede abrir
	mov handleLecturas, eax

	; se lee el archivo, el numero que dio createfile, donde poner los bytes, maximo a leer, cuantos bytes leyo, se espera a que termine de leer
	INVOKE ReadFile, handleLecturas, OFFSET bufferEntrada, TAM_ENTRADA, OFFSET bytesLeidos, NULL
	cmp eax, 0
	je ErrorLeer; readFile regresa 0 cuando falla

	mov eax, intervalo
	call Delay; el mensaje de"Leyendo archivo..." se pone visible un intervalo

;Etapa 4 Mostrar las lecturas
	mov eax, OFFSET bufferEntrada
	add eax, bytesLeidos
	mov finDatos, eax ; solo se procesan los bytes que readFile dio
	mov esi, OFFSET bufferEntrada; en ESI se recorre el archivo letra por letra

	mov numero, 0
	mov largoSalida, 0
	INVOKE Agregar, OFFSET encabezado

SaltarEncabezado:; se salta el encabezado por que no son lecturas
	cmp esi, finDatos
	jae Guardar
	mov al, [esi]
	inc esi
	cmp al, 10; 10 = fin del renglon
	jne SaltarEncabezado
	 
SiguienteRenglon:
	mov edi, OFFSET temperatura; se mueve edi a donde se copia la temperatura
CopiarTemp:
	cmp esi, finDatos
	jae FinTemp
	mov al, [esi]
	inc esi
	cmp al, 10 ;10 = fin del renglon
	je FinTemp
	cmp al, 13; 13 se ignora
	je CopiarTemp
	mov [edi], al
	inc edi
	jmp CopiarTemp
FinTemp:
	mov al,0 ; cerrar el texto con 0
	mov [edi], al

	cmp edi, OFFSET temperatura;si edi no avanzo el renglon estaba vacio
	je RevisarFin

	inc numero
	call NumeroATexto;se pasa de nuemro a texto

	; Se muestra la lectura
	INVOKE MostrarEstado, lightGreen + (black*16), OFFSET msgLectura
	mov edx, inicioNumero
	call WriteString
	mov edx, OFFSET msgDosPuntos
	call WriteString
	mov edx, OFFSET temperatura
	call WriteString
	mov edx, OFFSET msgGrados
	call WriteString

	; Se agrega el sitio, numero y temperatura
	INVOKE Agregar, OFFSET sitio
	INVOKE Agregar, OFFSET coma
	INVOKE Agregar, inicioNumero
	INVOKE Agregar, OFFSET coma
	INVOKE Agregar, OFFSET temperatura
	INVOKE Agregar, OFFSET saltoLinea

	mov eax, intervalo
	call Delay; Se espera el intervalo de sensor.ini

RevisarFin:
	cmp esi, finDatos
	jb SiguienteRenglon

;Etapa 5 Guardar y finalizar
Guardar:
	;si resultados.csv ya existe lo reemplaza CREATE_ALWAYS
	INVOKE CreateFile, OFFSET rutaResultados, GENERIC_WRITE, DO_NOT_SHARE, NULL, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, 0
	cmp eax, INVALID_HANDLE_VALUE
	je ErrorEscribir
	mov handleResultados, eax

	INVOKE WriteFile, handleResultados, OFFSET bufferSalida, largoSalida, OFFSET bytesEscritos, NULL
	cmp eax, 0
	je ErrorEscribirCerrar; regresa 0 cuando falla
	mov eax, bytesEscritos
	cmp eax, largoSalida
	jne ErrorEscribirCerrar; no se guardaron todos los bytes

	INVOKE CloseHandle, handleResultados
	INVOKE CloseHandle, handleLecturas
	INVOKE MostrarEstado, lightGreen + (black*16), OFFSET msgTerminado
	jmp EsperarRetiro

;errores
ErrorAbrir:
	INVOKE MostrarEstado, lightRed + (black*16), OFFSET msgErrorAbrir
	jmp EsperarRetiro

ErrorLeer:
	INVOKE CloseHandle, handleLecturas
	INVOKE MostrarEstado, lightRed + (black*16), OFFSET msgErrorLeer
	jmp EsperarRetiro

ErrorEscribirCerrar:
	INVOKE CloseHandle, handleResultados
ErrorEscribir:
	INVOKE CloseHandle, handleLecturas
	INVOKE MostrarEstado, red + (black*16), OFFSET msgErrorEscribir
	jmp EsperarRetiro

;Etapa 6 Volver a esperar
EsperarRetiro:
	mov eax, revisionMs
	call Delay
	INVOKE GetLogicalDrives
	test eax, bitUnidad; sigue encendido el bit de la usb
	jnz EsperarRetiro; si sigue conectada no hace nada

	mov mascaraAnterior, eax;si ya se retiro actualizar y volver a esperar
	jmp Esperar;no hay ret por lo que el programa se queda abierto
EstacionMonitoreo ENDP


MostrarEstado PROC color:DWORD, mensaje:DWORD;se borra el renglon de estado y escribe un mensaje con color.
	;Se borra el renglon completo con espacios sobre negro
	mov dl, 0
	mov dh, filaEstado
	call Gotoxy
	mov eax, lightGray + (black*16)
	call SetTextColor
	mov edx, OFFSET espacios
	call WriteString
	;Se regresa al inicio del renglon y escribe el mensaje
	mov dl, 0
	mov dh, filaEstado
	call Gotoxy
	mov eax, color
	call SetTextColor
	mov edx, mensaje
	call WriteString
	ret
MostrarEstado ENDP

LeerPerfil PROC;Abre sensor.ini y saca SITIO e INTERVALO_MS.
;regresa eax = 1 si lo encontro y lo leyo. eax = 0 si no.
	INVOKE CreateFile, OFFSET rutaIni, GENERIC_READ, DO_NOT_SHARE, NULL, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, 0
	cmp eax, INVALID_HANDLE_VALUE
	je SinPerfil; la usb no tiene sensor.ini
	mov handleIni, eax

	INVOKE ReadFile, handleIni, OFFSET bufferEntrada, TAM_ENTRADA, OFFSET bytesLeidos, NULL
	mov ebx, eax; guarda el resultado de readFile .0 si fallo
	INVOKE CloseHandle, handleIni; sensor.ini ya no se necesita abierto
	cmp ebx, 0
	je SinPerfil

	mov eax, OFFSET bufferEntrada
	add eax, bytesLeidos
	mov finDatos, eax; solo se procesan los bytes que readFile dio
	mov esi, OFFSET bufferEntrada

;SITIO es el texto despues del primer =
BuscarIgual1:
	cmp esi, finDatos
	jae SinPerfil; se acabo el archivo sin encontrar el igual
	mov al, [esi]
	inc esi
	cmp al, '='
	jne BuscarIgual1

	mov edi, OFFSET sitio
CopiarSitio:
	cmp esi, finDatos
	jae FinSitio
	mov al, [esi]
	cmp al, 13
	je FinSitio
	cmp al, 10
	je FinSitio
	mov [edi], al
	inc esi
	inc edi
	jmp CopiarSitio
FinSitio:
	mov al,0 ; cerrar el texto con 0
	mov [edi], al
;INTERVALO_MS es el numero despues del segundo =
BuscarIgual2:
	cmp esi, finDatos
	jae SinPerfil
	mov al, [esi]
	inc esi
	cmp al, '='
	jne BuscarIgual2

;se convierte el texto a numero
	mov intervalo, 0
ConvertirIntervalo:
	cmp esi, finDatos
	jae FinIntervalo
	mov ebx, 0
	mov bl, [esi]; bl es el caracter actual
	cmp bl, '0'
	jb FinIntervalo; no es digito
	cmp bl, '9'
	ja FinIntervalo
	sub bl, '0'; caracter a numeor
	mov eax, intervalo
	mov ecx, 10
	mul ecx; eax = intervalo * 10
	add eax, ebx; se suma el digito nuevo
	mov intervalo, eax
	inc esi
	jmp ConvertirIntervalo
FinIntervalo:
	mov eax, 1
	ret

SinPerfil:
	mov eax, 0
	ret
LeerPerfil ENDP

NumeroATexto PROC
;convierte numero a texto
	mov eax, numero
	mov edi, OFFSET numTexto + 9;se llena de derecha a izquierda
	mov ebx, 10
SacarDigito:
	mov edx, 0
	div ebx
	add dl, '0'
	mov [edi], dl
	dec edi
	cmp eax, 0
	jne SacarDigito
	inc edi
	mov inicioNumero, edi
	ret
NumeroATexto ENDP

Agregar PROC texto:DWORD
; se copia el texto al final de bufferSalida y aumenta largoSalida.
	mov ebx, texto ;ebx es de donde se copia
	mov edi, OFFSET bufferSalida
	add edi, largoSalida ; EDI es elfinal de lo que ya se lleva
CopiarLetra:
	mov al, [ebx]
	cmp al, 0
	je FinAgregar ;termino el texto
	mov [edi], al
	inc ebx
	inc edi
	inc largoSalida
	jmp CopiarLetra
FinAgregar:
	ret
Agregar ENDP
;se deja solo END porque el main esta en main.c
END