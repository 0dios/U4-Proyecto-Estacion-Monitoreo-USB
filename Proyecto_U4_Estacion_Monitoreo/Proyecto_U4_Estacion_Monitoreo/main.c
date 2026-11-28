//Proyecto Unidad 4 Estacion de monitoreo
//este codigo en c llama al programa principal escrito en ensamblador
//el procedimiento de EstacionMonitoreo recibe 2 valores: la fila de los mensajes y cada cuanto revisar las unidades
void _stdcall EstacionMonitoreo(int fila, int revisionMs);

int main(void)
{
	int fila = 2;//renglon de la consola donde se muestran los mensajes 
	int revisionMs = 500;//milisegundos entre cada revision

	EstacionMonitoreo(fila, revisionMs);//nunca regresa por lo que el programa se queda abierto

	return 0;
};
