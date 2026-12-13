// Escenario 01: HTTP flood contra la app whoami (sin protecciones)
// Simula muchos clientes pidiendo la web lo más rápido posible

import http from 'k6/http';    // Módulo de k6 para hacer peticiones HTTP
import { check } from 'k6';    // Módulo para comprobar las respuestas

// Configuración del ataque: "stages" = fases con número de atacantes virtuales (VUs)
export const options = {
  stages: [
    { duration: '30s', target: 50 },   // Subida: de 0 a 50 atacantes en 30 s
    { duration: '1m',  target: 200 },  // Escalada: hasta 200 atacantes en 1 min
    { duration: '1m',  target: 200 },  // Pico: 200 atacantes durante 1 min
    { duration: '30s', target: 0 },    // Bajada: fin del ataque
  ],
};

// Lo que hace cada atacante virtual, en bucle y sin pausas (por eso es un "flood")
export default function () {
  const res = http.get('http://192.168.1.220/');           // Petición a la IP de Traefik
  check(res, { 'respuesta 200': (r) => r.status === 200 }); // ¿Respondió bien?
}
