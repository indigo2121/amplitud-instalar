# Amplitud by PRESIONLAB · instalador

En Proxmox, **Datacenter → tu nodo → Shell**, pega esta línea y sigue el asistente:

```bash
bash -c "$(curl -fsSL https://raw.githubusercontent.com/indigo2121/amplitud-instalar/main/instalar.sh)"
```

Necesitas el **código de acceso** que te entrega PRESIONLAB. El asistente lo pide, lo comprueba y crea un
contenedor nuevo con Amplitud, sin tocar tus otros contenedores. Al terminar abres `http://IP:8090` en el navegador.

Uso solo con autorización de PRESIONLAB. © 2026 PRESIONLAB. Todos los derechos reservados.
