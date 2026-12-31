/// Spanish texts of the reason codes. The English ones are generated from the
/// PLC sources (`reason_catalog.g.dart`); these are written by hand, and
/// `test/catalog_completeness_test.dart` fails when a code has none.
library;

const reasonSpanish = <String, String>{
  'std.reason.10': 'Tarea excedida.',
  'std.reason.10.action':
      'Reduzca la carga de la tarea y revise el trabajo del PLC que más tarda antes de reiniciar.',
  'std.reason.10.consequence':
      'Puede perderse la temporización determinista del control.',
  'std.reason.11': 'Fluctuación de tarea alta.',
  'std.reason.11.action':
      'Revise la carga de la tarea, las prioridades y las perturbaciones externas de temporización.',
  'std.reason.11.consequence':
      'El comportamiento y las mediciones que dependen del tiempo pueden ser menos fiables.',
  'std.reason.12': 'Carga de CPU alta.',
  'std.reason.12.action':
      'Identifique qué consume CPU de forma sostenida y recupere capacidad del controlador.',
  'std.reason.12.consequence':
      'Si la carga aumenta, las tareas pueden incumplir sus plazos.',
  'std.reason.13': 'Memoria baja.',
  'std.reason.13.action':
      'Detenga los consumidores no esenciales e investigue el crecimiento de memoria del controlador.',
  'std.reason.13.consequence':
      'El sistema de ejecución puede volverse inestable o rechazar trabajo nuevo.',
  'std.reason.14': 'Temperatura del IPC alta.',
  'std.reason.14.action':
      'Revise la refrigeración del gabinete, los filtros, los ventiladores y la temperatura ambiente.',
  'std.reason.14.consequence':
      'El controlador puede reducir su velocidad o detenerse para proteger el hardware.',
  'std.reason.15': 'Falla del maestro del bus de campo.',
  'std.reason.15.action':
      'Revise el estado del maestro del bus de campo, el cableado, la alimentación y el primer nodo con falla.',
  'std.reason.15.consequence':
      'Los dispositivos de campo no están disponibles o ya no son fiables.',
  'std.reason.16': 'Se perdió la sincronización DC.',
  'std.reason.16.action':
      'Revise la referencia de los relojes distribuidos, el cableado y el estado de sincronización de los esclavos.',
  'std.reason.16.consequence':
      'El movimiento sincronizado y las marcas de tiempo pueden desviarse.',
  'std.reason.17': 'Se perdió la sincronización horaria.',
  'std.reason.17.action':
      'Restablezca la fuente de hora configurada de la planta y verifique que la diferencia converja.',
  'std.reason.17.consequence':
      'No se puede confiar en el orden horario de los eventos entre sistemas.',
  'std.reason.18': 'Desviación de un suministro.',
  'std.reason.18.action':
      'Devuelva el suministro indicado a su rango de operación calificado.',
  'std.reason.18.consequence':
      'La operación del equipo puede quedar inhibida o la calidad del proceso puede degradarse.',
  'std.reason.19': 'Falla de ventilador del IPC.',
  'std.reason.19.action':
      'Revise y reemplace el ventilador indicado del IPC o del gabinete.',
  'std.reason.19.consequence':
      'La temperatura del controlador puede subir y acortar la vida del equipo.',
  'std.reason.20': 'Almacenamiento en mal estado.',
  'std.reason.20.action':
      'Respalde los datos necesarios y reemplace el dispositivo de almacenamiento que se está degradando.',
  'std.reason.20.consequence':
      'Pueden perderse registros, recetas o datos de ejecución.',
  'std.reason.21': 'Métricas del controlador no disponibles.',
  'std.reason.21.action':
      'Verifique que estén configurados la sonda de estado del equipo y los servicios de plataforma necesarios.',
  'std.reason.21.consequence':
      'No se puede supervisar el estado del controlador.',
  'std.reason.22': 'El controlador pide mantenimiento.',
  'std.reason.22.action':
      'Busque la causa en el diagnóstico del controlador; si hay un trabajo de forzado activo desde la herramienta de ingeniería, termínelo antes de producir, salvo que su responsable lo haya autorizado.',
  'std.reason.22.consequence':
      'Las entradas o salidas forzadas ya no siguen el programa, o un componente necesita mantenimiento pronto.',
  'std.reason.2001': 'Tiempo agotado.',
  'std.reason.2001.action':
      'Revise la condición esperada que se indica y el módulo al que pertenece antes de restablecer.',
  'std.reason.2001.consequence':
      'El comando o la secuencia no puede completarse en el tiempo permitido.',
  'std.reason.2002': 'Permisivo no cumplido.',
  'std.reason.2002.action':
      'Restablezca cada permisivo fallido que muestra el informe de liberación.',
  'std.reason.2002.consequence': 'La acción solicitada sigue inhibida.',
  'std.reason.2003': 'Enclavamiento perdido.',
  'std.reason.2003.action':
      'Restablezca el primer enclavamiento que cayó y averigüe por qué cambió durante la operación.',
  'std.reason.2003.consequence':
      'Las salidas se retiran y la operación activa no puede continuar.',
  'std.reason.2004': 'Receta no válida.',
  'std.reason.2004.action':
      'Seleccione o corrija una receta cuyo esquema y valores sean válidos para todo el conjunto de módulos.',
  'std.reason.2004.consequence':
      'El cambio de modelo se rechaza sin aplicar una configuración parcial.',
  'std.reason.2005': 'Paso detenido.',
  'std.reason.2005.action':
      'Siga la condición pendiente del paso actual hasta el módulo de origen indicado.',
  'std.reason.2005.consequence':
      'La secuencia está esperando más de lo previsto.',
  'std.reason.2006': 'Reintentos agotados.',
  'std.reason.2006.action':
      'Corrija la falla de fondo que se repite antes de restablecer el estado de reintentos.',
  'std.reason.2006.consequence':
      'La recuperación automática se detuvo y la producción no puede continuar.',
  'std.reason.2007': 'Tiempo de ciclo degradado.',
  'std.reason.2007.action':
      'Revise la tendencia del paso o comando indicado y programe mantenimiento correctivo.',
  'std.reason.2007.consequence':
      'El rendimiento está bajando aunque la producción pueda continuar.',
  'std.reason.2008': 'Comando no admitido.',
  'std.reason.2008.action':
      'Corrija quien envía el comando o el catálogo de comandos para usar un valor admitido.',
  'std.reason.2008.consequence': 'El comando solicitado se rechaza.',
  'std.reason.2010': 'Tiempo de enlace agotado.',
  'std.reason.2010.action':
      'Revise la conexión indicada, la disponibilidad del otro equipo y la ruta de red.',
  'std.reason.2010.consequence':
      'El dispositivo o servicio externo ya no se comunica.',
  'std.reason.2011': 'Dispositivo no listo.',
  'std.reason.2011.action':
      'Devuelva el dispositivo externo a su estado de listo documentado.',
  'std.reason.2011.consequence':
      'La operación solicitada al dispositivo sigue sin estar disponible.',
  'std.reason.2012': 'Error de protocolo del dispositivo.',
  'std.reason.2012.action':
      'Verifique el perfil del dispositivo, el protocolo configurado y la respuesta recibida.',
  'std.reason.2012.consequence':
      'Los datos del dispositivo no pueden interpretarse de forma fiable.',
  'std.reason.2020': 'Falló la lectura del portador.',
  'std.reason.2020.action':
      'Revise el lector del portador, el medio de identificación y la conexión del proveedor.',
  'std.reason.2020.consequence':
      'No se pueden establecer la identidad ni la genealogía de la pieza.',
  'std.reason.2021': 'Falló la escritura del portador.',
  'std.reason.2021.action':
      'Restablezca el proveedor del portador y escriba el resultado antes de liberar la pieza.',
  'std.reason.2021.consequence':
      'El resultado de producción podría no acompañar a la pieza física.',
  'std.reason.2022': 'La identidad de la pieza no coincide.',
  'std.reason.2022.action':
      'Aparte la pieza y concilie su identidad física con el registro activo.',
  'std.reason.2022.consequence':
      'La genealogía o el proceso podrían asignarse a la pieza equivocada.',
  'std.reason.2023': 'Registro de resultado rechazado.',
  'std.reason.2023.action':
      'Corrija el esquema o la capacidad del resultado antes de reprocesar o liberar la pieza.',
  'std.reason.2023.consequence':
      'No se registró la evidencia de calidad requerida.',
  'std.reason.2024': 'Pieza recibida.',
  'std.reason.2024.consequence':
      'La identidad de la pieza se confirmó a la entrada de la estación.',
  'std.reason.2025': 'Proceso de la pieza iniciado.',
  'std.reason.2025.consequence':
      'Comenzó el proceso de valor agregado de la pieza.',
  'std.reason.2026': 'Pieza procesada.',
  'std.reason.2026.consequence': 'El resultado de la pieza quedó registrado.',
  'std.reason.2027': 'Proceso de la pieza cancelado.',
  'std.reason.2027.consequence':
      'La pieza salió del proceso sin un resultado completo.',
  'std.reason.2028': 'Límite de piezas NOK alcanzado.',
  'std.reason.2028.action':
      'Aparte las piezas hechas desde el primer rechazo y encuentre la causa antes de restablecer.',
  'std.reason.2028.consequence': 'La estación seguiría produciendo rechazos.',
  'std.reason.2030': 'Opción de puesta en marcha activa.',
  'std.reason.2030.action':
      'Vuelva a compilar y descargar esta estación sin la opción de ingeniería indicada antes de FAT/SAT y de liberarla a producción (Core 7.5).',
  'std.reason.2030.consequence':
      'Este controlador ejecuta una versión de puesta en marcha que se aparta a propósito de su configuración de producción.',
  'std.reason.2040': 'Se perdió la configuración guardada.',
  'std.reason.2040.action':
      'Restablezca la configuración del módulo indicado antes de producir: vuelva a introducir sus valores o cargue un conjunto de parámetros guardado, y después confirme la pérdida con nivel ENGINEER.',
  'std.reason.2040.consequence':
      'El módulo indicado funciona con sus valores compilados por defecto y no con los valores con los que se puso en marcha esta máquina.',
  'std.reason.2041': 'No se pudo guardar la configuración.',
  'std.reason.2041.action':
      'Investigue el almacenamiento persistente del controlador antes de reiniciar: la configuración aceptada desde la última escritura correcta no sobrevivirá a un reinicio.',
  'std.reason.2041.consequence':
      'Los cambios de configuración aceptados están activos pero no guardados, así que la estación volverá sin aviso a valores anteriores en el próximo reinicio.',
  'std.reason.2042': 'Conjunto de parámetros rechazado.',
  'std.reason.2042.action':
      'Corrija en el conjunto de parámetros el valor que indican el ámbito y la clave, o tome un conjunto nuevo de una máquina con esta versión de software, y vuelva a cargarlo.',
  'std.reason.2042.consequence':
      'El conjunto de parámetros no se aplicó; la máquina conservó por completo su parametrización anterior.',
  'std.reason.2043': 'Conjunto de parámetros aplicado.',
  'std.reason.2043.consequence':
      'Un conjunto de parámetros con nombre reemplazó la configuración de esta unidad raíz; el nombre y el número de registros están en el registro de auditoría.',
  'std.reason.2044': 'Imagen de recuperación de alarmas no válida.',
  'std.reason.2044.action':
      'Revise el estado de la máquina antes de restablecer: pueden faltar alarmas anteriores al reinicio. Haga revisar la memoria remanente del controlador.',
  'std.reason.2044.consequence':
      'Se perdieron la lista de alarmas y su duración de antes del reinicio.',
  'std.reason.2901': 'Falla de prueba.',
  'std.reason.2901.consequence':
      'Falla de autoprueba del framework; nunca se genera en producción.',
  'std.reason.10001': 'No hay portapiezas en el separador.',
  'std.reason.10001.action':
      'Revise la alimentación anterior, el sensor de presencia y que un portapiezas haya llegado realmente al separador.',
  'std.reason.10001.consequence':
      'No había portapiezas que liberar, así que el ciclo no puede continuar.',
  'std.reason.10002': 'El portapiezas no salió del separador.',
  'std.reason.10002.action':
      'Revise la mecánica del tope, el suministro de aire, la salida de la válvula y si el sensor de presencia quedó atascado.',
  'std.reason.10002.consequence':
      'El portapiezas no salió del separador, así que es probable un atasco.',
  'std.reason.10003': 'El portapiezas no llegó.',
  'std.reason.10003.action':
      'Verifique que el transportador posterior esté en marcha y revise el sensor de salida.',
  'std.reason.10003.consequence':
      'El portapiezas liberado no se detectó más adelante y puede estar perdido o detenido.',
  'std.reason.10004': 'Sin confirmación de separador abierto.',
  'std.reason.10004.action':
      'Revise el sensor de apertura y la mecánica del tope; confirme que la estación está configurada para usar esta señal.',
  'std.reason.10004.consequence':
      'El separador no puede demostrar que se abrió, así que no se puede confiar en la liberación.',
  'std.reason.10005': 'La posición posterior no se liberó.',
  'std.reason.10005.action':
      'Busque un portapiezas detenido sobre el sensor posterior y revise si ese sensor quedó atascado.',
  'std.reason.10005.consequence':
      'La posición posterior no se liberó, así que la próxima liberación chocaría.',
  'std.reason.10101': 'Cilindro no extendido.',
  'std.reason.10101.action':
      'Revise el suministro de aire, la salida de la válvula, la mecánica y el sensor de extendido.',
  'std.reason.10101.consequence':
      'El cilindro no puede demostrar su posición extendida.',
  'std.reason.10102': 'Cilindro no retraído.',
  'std.reason.10102.action':
      'Revise el suministro de aire, la salida de la válvula, la mecánica y el sensor de retraído.',
  'std.reason.10102.consequence':
      'El cilindro no puede demostrar su posición retraída.',
  'std.reason.10103': 'Ambos sensores del cilindro activos.',
  'std.reason.10103.action':
      'Detenga la operación y corrija el estado contradictorio de los sensores del cilindro.',
  'std.reason.10103.consequence':
      'La posición del cilindro es físicamente imposible y no es fiable.',
  'std.reason.10111': 'El cilindro no llegó a inicio.',
  'std.reason.10111.action':
      'Busque un atasco, verifique el aire y la válvula, y revise el sensor de inicio.',
  'std.reason.10111.consequence':
      'El cilindro no puede completar el movimiento a inicio.',
  'std.reason.10112': 'El cilindro no llegó a trabajo.',
  'std.reason.10112.action':
      'Busque un atasco, verifique el aire y la válvula, y revise el sensor de trabajo.',
  'std.reason.10112.consequence':
      'El cilindro no puede completar el movimiento a trabajo.',
  'std.reason.10113': 'Posición del cilindro no plausible.',
  'std.reason.10113.action':
      'Detenga la operación y repare la señal de posición contradictoria.',
  'std.reason.10113.consequence':
      'La posición del cilindro no puede establecerse de forma segura ni fiable.',
  'std.reason.10114': 'Se perdió el sensor del cilindro.',
  'std.reason.10114.action':
      'Revise el sensor de posición activo, el cableado y el objetivo mecánico.',
  'std.reason.10114.consequence':
      'Se perdió una posición del cilindro que ya estaba confirmada.',
  'std.reason.10115': 'Configuración del cilindro no válida.',
  'std.reason.10115.action':
      'Corrija la carrera, el tiempo límite y los sensores del cilindro y vuelva a cargar la receta.',
  'std.reason.10115.consequence':
      'El comando del cilindro no puede ejecutarse con una supervisión válida.',
  'std.reason.10116': 'Discrepancia en el cilindro.',
  'std.reason.10116.action':
      'Revise los dos sensores redundantes, sus objetivos y el cableado antes de restablecer.',
  'std.reason.10116.consequence':
      'Los canales de posición redundantes difieren más allá del intervalo calificado.',
  'std.reason.10201': 'Destino del eje fuera de rango.',
  'std.reason.10201.action':
      'Corrija el destino ordenado, o los límites de software de la receta si el movimiento es realmente necesario.',
  'std.reason.10201.consequence':
      'El movimiento se rechazó antes de empezar; el eje no se ha movido.',
  'std.reason.10202': 'Tiempo de movimiento del eje agotado.',
  'std.reason.10202.action':
      'Busque una obstrucción mecánica y compare el tiempo límite con la velocidad y la distancia configuradas.',
  'std.reason.10202.consequence':
      'El eje no llegó a su destino a tiempo y se detuvo.',
  'std.reason.10203': 'Falla del accionamiento del eje.',
  'std.reason.10203.action':
      'Lea el diagnóstico del propio accionamiento, borre la falla en él y después restablezca y referencie de nuevo el eje.',
  'std.reason.10203.consequence':
      'El accionamiento rechazó o canceló el movimiento; el eje no está bajo control hasta restablecerlo.',
  'std.reason.10204': 'Eje no referenciado.',
  'std.reason.10204.action':
      'Referencie el eje antes de ordenar un movimiento absoluto.',
  'std.reason.10204.consequence':
      'Sin una referencia las posiciones absolutas no tienen sentido, por eso se rechazó el movimiento.',
  'std.reason.10205': 'Movimiento manual del eje no habilitado.',
  'std.reason.10205.action':
      'Mantenga en su posición media el dispositivo de habilitación del terminal portátil mientras mueve el eje. Si está presionado y esto continúa, hay que revisar ese dispositivo o su conexión de seguridad antes de seguir programando puntos.',
  'std.reason.10205.consequence':
      'El movimiento manual se rechaza porque ningún dispositivo de habilitación con certificación de seguridad lo permite ahora.',
  'std.reason.10206': 'Movimiento manual del eje soltado.',
  'std.reason.10206.action':
      'Nada que hacer si soltó el control a propósito. Si todavía lo mantenía presionado, se interrumpió la conexión con el panel: revise el enlace del terminal portátil antes de volver a mover el eje.',
  'std.reason.10206.consequence':
      'El eje se detuvo porque dejó de llegar la solicitud de movimiento manual.',
  'std.reason.10207': 'Posición del eje no declarada.',
  'std.reason.10207.action':
      'Declare la posición en el programa principal del proyecto, u ordene una que esté declarada.',
  'std.reason.10207.consequence':
      'El movimiento indicó una posición que esta instalación nunca declaró.',
  'std.reason.10208': 'Parámetro del eje fuera de rango.',
  'std.reason.10208.action':
      'Ordene una escala de velocidad dentro de la banda configurada, o fije el paso manual antes de avanzar por pasos.',
  'std.reason.10208.consequence':
      'El movimiento se rechazó antes de empezar; el eje no arrancó.',
  'std.reason.10209': 'Configuración del eje no válida.',
  'std.reason.10209.action':
      'Corrija la banda de escala de velocidad (mínimo positivo, en orden, máximo 100 por ciento) y vuelva a cargar la receta.',
  'std.reason.10209.consequence':
      'El comando del eje no puede ejecutarse con una supervisión válida.',
  'std.reason.10301': 'Punto del robot inalcanzable.',
  'std.reason.10301.action':
      'Verifique que la herramienta y el sistema de coordenadas sean los correctos para este producto y que el punto programado siga al alcance. Vuelva a programar el punto si cambió el utillaje o la pinza.',
  'std.reason.10301.consequence':
      'El movimiento se rechaza antes de empezar porque el robot no alcanza el punto ordenado con la herramienta y las coordenadas activas.',
  'std.reason.10302': 'Punto del robot desconocido.',
  'std.reason.10302.action':
      'Revise el número de punto, trayectoria o palé que indica el comando; prográmelo en el controlador del robot, o corrija el número en el programa o en la declaración del movimiento manual.',
  'std.reason.10302.consequence':
      'El movimiento se rechaza antes de que el robot se mueva; nunca se envía a una posición por defecto.',
  'std.reason.10303': 'Tiempo de movimiento del robot agotado.',
  'std.reason.10303.action':
      'Busque una obstrucción en la trayectoria programada, confirme la falla y repita el comando. Si el robot muestra una falla propia, léala primero en su terminal.',
  'std.reason.10303.consequence':
      'El robot se detuvo a mitad del movimiento y la secuencia no puede avanzar hasta repetirlo.',
  'std.reason.10304': 'Falla del controlador del robot.',
  'std.reason.10304.action':
      'Lea la falla en el terminal o la pantalla del robot (su texto aparece en el diagnóstico), elimine allí la causa y confirme la falla en el controlador antes de reiniciar la secuencia.',
  'std.reason.10304.consequence':
      'El robot se detuvo y no acepta ningún comando de movimiento hasta que se confirme su propia falla.',
  'std.reason.10305': 'Robot no referenciado.',
  'std.reason.10305.action':
      'Referencie el robot antes de ordenar movimiento. Ejecute el comando HOME, o haga la referencia desde el controlador del robot, y espere a que indique que está referenciado.',
  'std.reason.10305.consequence':
      'El movimiento se rechaza porque el robot no tiene una referencia de posición válida.',
  'std.reason.10307': 'Se perdió la señal de seguridad del robot.',
  'std.reason.10307.action':
      'Averigüe por qué la función de seguridad detuvo el robot (resguardo, paro de emergencia, zona segura); una vez restablecido el sistema de seguridad, conecte la potencia del robot de forma deliberada y reinicie desde una posición definida.',
  'std.reason.10307.consequence':
      'El robot se detuvo y se desconectaron sus accionamientos; no vuelve a arrancar por sí solo.',
  'std.reason.10308': 'El robot no tiene ruta.',
  'std.reason.10308.action':
      'Revise el grafo de rutas del robot: no hay una trayectoria que una las dos posiciones. Agregue el enlace que falta entre puntos auxiliares o corrija el punto auxiliar asignado al nido.',
  'std.reason.10308.consequence':
      'El movimiento no puede planificarse, así que la secuencia se detiene antes de que el robot deje su posición actual.',
  'std.reason.10310': 'Sin punto auxiliar para el nido.',
  'std.reason.10310.action':
      'Revise los puntos auxiliares del nido: ninguno es válido para este sentido de marcha. De un nido de un solo sentido no se puede salir por donde se entró, salvo que se defina un corredor DEPART.',
  'std.reason.10310.consequence':
      'El movimiento no puede planificarse; el robot mantiene su posición en vez de acercarse al nido por una dirección no programada.',
  'std.reason.10311': 'Modo del robot no permitido.',
  'std.reason.10311.action':
      'Ponga el controlador del robot en modo Automático/Remoto, espere a que cambie el modo indicado y repita el comando. El movimiento manual, en cambio, requiere un modo manual.',
  'std.reason.10311.consequence':
      'El movimiento se rechaza porque el modo del controlador no lo permite.',
  'std.reason.10313': 'Paro de protección del robot.',
  'std.reason.10313.action':
      'Elimine la colisión o el disparo de la protección en el controlador del robot, revise si la herramienta y el utillaje tienen daños y confirme la falla en el controlador antes de reiniciar.',
  'std.reason.10313.consequence':
      'El robot se detuvo por su dispositivo de protección y no acepta movimiento hasta que se confirme allí el disparo.',
  'std.reason.10314': 'Parámetro del robot fuera de rango.',
  'std.reason.10314.action':
      'Corrija la escala de velocidad ordenada según el rango configurado para este producto, o pida a ingeniería ampliar la banda si el producto realmente lo necesita.',
  'std.reason.10314.consequence':
      'El comando se rechaza antes del movimiento porque un parámetro está fuera de su banda configurada.',
  'std.reason.10315': 'El robot no puede reanudar.',
  'std.reason.10315.action':
      'El brazo se movió mientras la secuencia estaba en espera. Recupérelo llevándolo a una posición definida desde la zona actual, o muévalo en manual a una posición conocida, y reinicie el paso.',
  'std.reason.10315.consequence':
      'El movimiento en espera no puede reanudarse donde se detuvo; hace falta recuperarlo antes de que la secuencia continúe.',
  'std.reason.10316': 'Configuración del robot no válida.',
  'std.reason.10316.action':
      'Corrija la configuración del robot (banda de velocidad positiva, en orden y máximo 100 por ciento, topes de 0 a 100, un modo por defecto real, tiempos distintos de cero) y vuelva a cargarla.',
  'std.reason.10316.consequence':
      'El módulo del robot no puede funcionar con una supervisión válida; su configuración no se aplicó.',
  'std.reason.10317': 'Falló la rutina del robot.',
  'std.reason.10317.action':
      'Lea el informe del propio controlador del robot sobre la prueba de frenos o el recorrido de referencia seguro, y haga que una persona calificada revise los frenos o la medición de posición antes de volver a usar el robot.',
  'std.reason.10317.consequence':
      'El controlador sigue pidiendo la rutina; él decide qué puede hacer el robot hasta que la rutina termine bien.',
  'std.reason.10401': 'Falla del canal del dispositivo.',
  'std.reason.10401.action':
      'Revise el estado del canal de datos, la dirección del equipo, el cableado y el servicio del otro extremo.',
  'std.reason.10401.consequence':
      'La comunicación con el dispositivo está en falla.',
  'std.reason.10402': 'Tiempo de respuesta del dispositivo agotado.',
  'std.reason.10402.action':
      'Verifique que el dispositivo esté conectado, responda y use el terminador configurado.',
  'std.reason.10402.consequence': 'La respuesta solicitada no llegó a tiempo.',
  'std.reason.10403': 'Respuesta no válida del dispositivo.',
  'std.reason.10403.action':
      'Compare los datos recibidos con el perfil configurado del dispositivo.',
  'std.reason.10403.consequence':
      'La respuesta se rechazó y no hay un resultado fiable.',
  'std.reason.10404': 'Dispositivo no conectado.',
  'std.reason.10404.action':
      'Abra o restablezca la conexión configurada del dispositivo antes de reintentar.',
  'std.reason.10404.consequence':
      'La solicitud se rechazó porque el dispositivo estaba desconectado.',
  'std.reason.10405': 'Configuración del dispositivo no válida.',
  'std.reason.10405.action':
      'Corrija la dirección, el puerto, el canal, el formato de trama y el perfil configurados.',
  'std.reason.10405.consequence':
      'El conector del dispositivo no puede arrancar.',
  'std.reason.10406': 'Desbordamiento de recepción del dispositivo.',
  'std.reason.10406.action':
      'Corrija el formato de trama o el tamaño máximo de los datos y revise la respuesta inesperada del dispositivo.',
  'std.reason.10406.consequence':
      'La respuesta completa no se conservó y no es fiable.',
  'std.reason.10501': 'Habilitación de potencia denegada.',
  'std.reason.10501.action':
      'Restablezca cada permisivo indicado de la potencia de control y rearme de forma deliberada.',
  'std.reason.10501.consequence':
      'El grupo de potencia solicitado sigue sin energía.',
  'std.reason.10502': 'Sin confirmación de potencia a tiempo.',
  'std.reason.10502.action':
      'Revise el contactor, el circuito de confirmación, la alimentación de control y el cableado del grupo de potencia.',
  'std.reason.10502.consequence':
      'El estado ordenado y el confirmado de la potencia de control no coinciden.',
  'std.reason.10601': 'Conflicto en los presostatos.',
  'std.reason.10601.action':
      'Revise los dos canales del presostato, el cableado y la presión neumática.',
  'std.reason.10601.consequence':
      'No se puede demostrar que haya aire con entradas contradictorias.',
  'std.reason.10701': 'Entrada analógica por debajo del rango.',
  'std.reason.10701.action':
      'Revise el sensor, su cableado y el rango escalado, y vuelva a medir.',
  'std.reason.10701.consequence':
      'El valor medido está por debajo del rango que acepta la estación.',
  'std.reason.10702': 'Entrada analógica por encima del rango.',
  'std.reason.10702.action':
      'Revise el sensor, su cableado y el rango escalado, y vuelva a medir.',
  'std.reason.10702.consequence':
      'El valor medido está por encima del rango que acepta la estación.',
  'std.reason.10703': 'Señal de entrada analógica no válida.',
  'std.reason.10703.action':
      'Revise la calidad del canal de entrada, el cableado y la configuración del módulo.',
  'std.reason.10703.consequence': 'No se puede medir con una señal no válida.',
  'std.reason.10704': 'Ajuste de la entrada analógica no válido.',
  'std.reason.10704.action':
      'Repita el ajuste de dos puntos; un par plausible solo se rechaza tras una restauración dañada o un cambio de estructura de datos.',
  'std.reason.10704.consequence':
      'Medir con un ajuste no plausible publicaría valores que nadie calibró.',
  'std.reason.10705': 'Entrada analógica inestable.',
  'std.reason.10705.action':
      'Deje que el valor se estabilice dentro de la banda configurada, o amplíe la banda o el tiempo límite de medición.',
  'std.reason.10705.consequence':
      'Un valor inestable no puede registrarse como medición.',
  'std.reason.10801': 'Destino de la salida analógica fuera de rango.',
  'std.reason.10801.action':
      'Ordene un valor dentro de la banda aceptada, o pida a ingeniería ampliarla.',
  'std.reason.10801.consequence':
      'El canal no se accionó; conserva su estado anterior.',
  'std.reason.10802': 'Configuración de la salida analógica no válida.',
  'std.reason.10802.action':
      'Corrija el escalado, la banda y el valor seguro configurados y vuelva a cargar la receta.',
  'std.reason.10802.consequence':
      'El canal no puede accionarse con una supervisión válida.',
  'std.reason.10901': 'La curva no cumple una ventana.',
  'std.reason.10901.action':
      'Revise la pieza y el proceso de la curva medida; compare la ventana con el proceso antes de cambiarla.',
  'std.reason.10901.consequence':
      'La curva medida no pasó por una ventana, o la cruzó por un borde no permitido.',
  'std.reason.10902': 'La curva sale de la envolvente.',
  'std.reason.10902.action':
      'Revise la pieza y el proceso de la curva medida; compare la envolvente con el proceso antes de cambiarla.',
  'std.reason.10902.consequence':
      'La curva medida cruzó una envolvente dentro de la cual debe permanecer.',
  'std.reason.10903': 'Curva incompleta.',
  'std.reason.10903.action':
      'Averigüe por qué la carrera o la medición terminó antes de tiempo y repita el ciclo.',
  'std.reason.10903.consequence':
      'La curva terminó antes de llegar a todas las ventanas y envolventes, así que no pudo evaluarse como OK.',
  'std.reason.10904': 'Especificación de la curva no válida.',
  'std.reason.10904.action':
      'Corrija la especificación de la curva (ventanas reales, envolventes con X creciente, al menos una regla) y vuelva a cargar la receta.',
  'std.reason.10904.consequence':
      'La curva no puede evaluarse; la receta no se aplicó.',
  'std.reason.11001': 'Sujeción no confirmada.',
  'std.reason.11001.action':
      'Revise cada módulo de la sujeción y restablezca la primera condición sin confirmar.',
  'std.reason.11001.consequence':
      'El módulo de equipo no puede demostrar el estado de sujeción solicitado.',
  'std.reason.11002': 'Se perdieron envíos de eventos pendientes.',
  'std.reason.11002.action':
      'Pida a un ingeniero comprobar qué eventos llegaron al sistema de planta y después confirme o descarte los envíos perdidos.',
  'std.reason.11002.consequence':
      'Los eventos que esperaban envío antes del reinicio podrían no llegar nunca al sistema de planta.',
};
