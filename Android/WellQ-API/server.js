const express = require('express');
const cors = require('cors');

const app = express();
app.use(cors());
app.use(express.json());

// --- DATOS FICTICIOS 

const doctors = [
  { id: 1, name: 'Dr. Gregory House', email: 'house@wellq.com', specialty: 'Diagnostician' },
  { id: 2, name: 'Dr. Meredith Grey', email: 'grey@wellq.com', specialty: 'General Surgery' },
  { id: 3, name: 'Dr. Derek Shepherd', email: 'shepherd@wellq.com', specialty: 'Neurosurgery' },
  { id: 4, name: 'Dr. Strange', email: 'strange@wellq.com', specialty: 'Sorcerer' }
];

const patients = [
  { id: 101, name: 'John Doe', rut: '11.111.111-1', email: 'john@example.com', doctorId: 1 },
  { id: 102, name: 'Jane Smith', rut: '22.222.222-2', email: 'jane@example.com', doctorId: null }, // Sin asignar
  { id: 103, name: 'Robert Ford', rut: '33.333.333-3', email: 'ford@example.com', doctorId: 2 },
  { id: 104, name: 'Alice Wonderland', rut: '44.444.444-4', email: 'alice@example.com', doctorId: null } // Sin asignar
];

const returnedDerivations = [
  { id: 1, patientId: 105, patientName: 'Carlos Reject', doctorId: 1, reason: 'Doctor con agenda completa', date: '2023-10-25' },
  { id: 2, patientId: 106, patientName: 'Ana Wrong', doctorId: 2, reason: 'Especialidad incorrecta', date: '2023-10-26' }
];

// Ruta de prueba
app.get('/', (req, res) => {
  res.json({ message: 'WellQ API running!' });
});

app.post('/api/health-register', (req, res) => {
  console.log('📌 Nuevo registro recibido desde la App:', req.body);

  const { fullName, email, rut } = req.body;

  // Creamos un nuevo objeto paciente con los datos de la App
  const newPatient = {
    id: Date.now(), // Generamos un ID único basado en la hora
    name: fullName || 'Usuario App', // Mapeamos fullName de la app a name de la api
    rut: rut || 'Sin RUT', // Si la app no manda RUT, ponemos uno por defecto
    email: email || 'sin-email@wellq.com',
    doctorId: null // Nace "sin asignar" para que aparezca en la lista de pendientes
  };

  // Lo guardamos en la lista en memoria
  patients.push(newPatient);

  console.log(`✅ Paciente ${newPatient.name} agregado a la base de datos en memoria.`);

  res.status(201).json({
    status: 'ok',
    message: 'Registro guardado y paciente creado exitosamente',
    patientId: newPatient.id
  });
});

// Doctor Feedback (UN SOLO ENDPOINT)
app.post('/api/doctor-feedback', (req, res) => {
  console.log('📩 Nuevo Doctor Feedback recibido:');
  console.log(JSON.stringify(req.body, null, 2));

  res.status(201).json({
    status: 'ok',
    message: 'Doctor feedback guardado correctamente'
  });
});

// -------------------------------------------------------------
// 1. Lookups: Buscar Pacientes
// Endpoint: /api/v1/lookups/patients
// Descripción: Buscar pacientes (filtro por nombre, rut, email)
// -------------------------------------------------------------
app.get('/api/v1/lookups/patients', (req, res) => {
  const { query } = req.query; // Recibe parámetro ?query=...

  console.log(`🔍 Buscando paciente con: ${query || 'Todos'}`);

  if (!query) {
    return res.json(patients); // Si no hay filtro, devuelve todos
  }

  const lowerQuery = query.toLowerCase();
  const filtered = patients.filter(p => 
    p.name.toLowerCase().includes(lowerQuery) || 
    p.rut.includes(lowerQuery) || 
    p.email.toLowerCase().includes(lowerQuery)
  );

  res.json(filtered);
});


// Descripción: Buscar doctores (autocompletado, por nombre o especialidad)
// -------------------------------------------------------------
app.get('/api/v1/lookups/doctors', (req, res) => {
  const { query } = req.query; 

  console.log(`🩺 Buscando doctor con: ${query || 'Todos'}`);

  if (!query) {
    return res.json(doctors);
  }

  const lowerQuery = query.toLowerCase();
  const filtered = doctors.filter(d => 
    d.name.toLowerCase().includes(lowerQuery) || 
    d.specialty.toLowerCase().includes(lowerQuery)
  );

  res.json(filtered);
});

// -------------------------------------------------------------
// 3. Patient Derivation: Listar pacientes no asignados
// Endpoint: /api/v1/patients/unassigned
// Descripción: Retorna la lista de pacientes que no tienen doctorId
// -------------------------------------------------------------
app.get('/api/v1/patients/unassigned', (req, res) => {
  const unassigned = patients.filter(p => p.doctorId === null);
  
  console.log(`📋 Listando ${unassigned.length} pacientes sin asignar`);
  res.json(unassigned);
});

// -------------------------------------------------------------
// 4. Patient Derivation: Asignar paciente (Individual)
// Endpoint: /api/v1/derivations/assign
// Método: POST
// Body esperado: { "patientId": 102, "doctorId": 1 }
// -------------------------------------------------------------
app.post('/api/v1/derivations/assign', (req, res) => {
  const { patientId, doctorId } = req.body;

  // Buscamos al paciente en nuestro array "falso"
  const patient = patients.find(p => p.id === parseInt(patientId));

  if (!patient) {
    return res.status(404).json({ error: 'Paciente no encontrado' });
  }

  // Actualizamos el dato en memoria
  patient.doctorId = parseInt(doctorId);

  console.log(`✅ Paciente ${patient.name} asignado al Doctor ID: ${doctorId}`);

  res.json({ 
    status: 'ok', 
    message: 'Asignación exitosa',
    data: patient 
  });
});

// -------------------------------------------------------------
// 5. Patient Derivation: Asignación Masiva (Bulk)
// Endpoint: /api/v1/derivations/assign/bulk
// Método: POST
// Body esperado: { "doctorId": 2, "patientIds": [102, 104] }
// -------------------------------------------------------------
app.post('/api/v1/derivations/assign/bulk', (req, res) => {
  const { doctorId, patientIds } = req.body;

  if (!patientIds || !Array.isArray(patientIds)) {
    return res.status(400).json({ error: 'Se requiere una lista de patientIds' });
  }

  let count = 0;

  // Recorremos la lista de IDs recibida y actualizamos
  patientIds.forEach(id => {
    const patient = patients.find(p => p.id === parseInt(id));
    if (patient) {
      patient.doctorId = parseInt(doctorId);
      count++;
    }
  });

  console.log(`📦 Lote procesado: ${count} pacientes asignados al Doctor ID: ${doctorId}`);

  res.json({ 
    status: 'ok', 
    message: `${count} pacientes asignados correctamente` 
  });
});

// -------------------------------------------------------------
// 
// Endpoint: /api/v1/doctors/{doctor_id}/patients
// Descripción: Retorna los pacientes asignados a un ID de doctor
// -------------------------------------------------------------
app.get('/api/v1/doctors/:doctor_id/patients', (req, res) => {
  const doctorId = parseInt(req.params.doctor_id);
  
  const myPatients = patients.filter(p => p.doctorId === doctorId);

  console.log(`👨‍⚕️ Listando pacientes del Doctor ID: ${doctorId}`);
  res.json(myPatients);
});

// -------------------------------------------------------------
// 
// Endpoint: /api/v1/derivations/assignment/{patient_id}
// Método: DELETE
// Descripción: Deja al paciente sin doctor (doctorId = null)
// -------------------------------------------------------------
app.delete('/api/v1/derivations/assignment/:patient_id', (req, res) => {
  const patientId = parseInt(req.params.patient_id);
  const patient = patients.find(p => p.id === patientId);

  if (!patient) {
    return res.status(404).json({ error: 'Paciente no encontrado' });
  }

  // "Borramos" la asignación poniéndolo en null
  patient.doctorId = null;

  console.log(`🗑️ Asignación eliminada para el paciente: ${patientId}`);
  res.json({ status: 'ok', message: 'Asignación eliminada correctamente' });
});

// -------------------------------------------------------------
// 
// Endpoint: /api/v1/doctors/with-assigned-count
// Descripción: Lista doctores y agrega campo "assigned_count"
// -------------------------------------------------------------
app.get('/api/v1/doctors/with-assigned-count', (req, res) => {
  // Creamos una copia de los doctores agregando el conteo
  const report = doctors.map(doc => {
    // Contamos cuántos pacientes tienen este doctorId
    const count = patients.filter(p => p.doctorId === doc.id).length;
    return {
      ...doc,
      assigned_count: count
    };
  });

  console.log('📊 Generando reporte de carga de doctores...');
  res.json(report);
});

// -------------------------------------------------------------
// 
// Endpoint: /api/v1/derivations/returned
// Descripción: Lista las derivaciones que fueron devueltas con su motivo
// -------------------------------------------------------------
app.get('/api/v1/derivations/returned', (req, res) => {
  console.log('⚠️ Consultando derivaciones rechazadas...');
  res.json(returnedDerivations);
});

// -------------------------------------------------------------
// 
// Endpoint: /api/v1/reports/patient-assignments
// Descripción: Genera un reporte detallado de pacientes con su doctor
// -------------------------------------------------------------
app.get('/api/v1/reports/patient-assignments', (req, res) => {
  // Filtramos solo los pacientes que TIENEN doctor asignado
  const assignedPatients = patients.filter(p => p.doctorId !== null);

  // Creamos el reporte cruzando datos (JOIN)
  const report = assignedPatients.map(p => {
    // Buscamos el nombre del doctor correspondiente
    const doctor = doctors.find(d => d.id === p.doctorId);
    
    return {
      patient_id: p.id,
      patient_name: p.name,
      patient_rut: p.rut,
      assigned_doctor: doctor ? doctor.name : 'Doctor Desconocido',
      doctor_specialty: doctor ? doctor.specialty : 'N/A',
      status: 'Assigned'
    };
  });

  console.log(`📑 Generando reporte: ${report.length} asignaciones activas.`);
  
  res.json({
    generated_at: new Date().toISOString(),
    total_assigned: report.length,
    data: report
  });
});

// -------------------------------------------------------------
// A. Guardar Sesión de Ejercicio (Workout)
// Endpoint: /api/v1/workouts
// -------------------------------------------------------------
const workouts = []; // Memoria temporal

app.post('/api/v1/workouts', (req, res) => {
  console.log('💪 Nueva sesión de ejercicio recibida:', req.body);
  workouts.push(req.body);
  res.status(201).json({ status: 'ok', message: 'Workout guardado' });
});

// -------------------------------------------------------------
// B. Guardar Hábito Completado
// Endpoint: /api/v1/habits
// -------------------------------------------------------------
const habitsHistory = []; // Memoria temporal

app.post('/api/v1/habits', (req, res) => {
  console.log('✅ Hábito completado recibido:', req.body);
  habitsHistory.push(req.body);
  res.status(201).json({ status: 'ok', message: 'Hábito registrado' });
});

// -------------------------------------------------------------
// C. Guardar Evento de Calendario
// Endpoint: /api/v1/calendar/events
// -------------------------------------------------------------
const calendarEvents = [];

app.post('/api/v1/calendar/events', (req, res) => {
  console.log('📅 Nuevo evento agendado:', req.body);
  calendarEvents.push(req.body);
  res.status(201).json({ status: 'ok', message: 'Evento registrado en la nube' });
});

// -------------------------------------------------------------
// D. Logs de Seguridad (Login)
// Endpoint: /api/v1/logs/auth
// -------------------------------------------------------------
app.post('/api/v1/logs/auth', (req, res) => {
  const { email, action, timestamp } = req.body;
  console.log(`🔐 LOG DE SEGURIDAD [${timestamp}]: Usuario ${email} realizó: ${action}`);
  res.status(200).json({ status: 'ok' });
});

// -------------------------------------------------------------
// E. Eventos de Usuario (Preferencias, Clics, Intereses)
// Endpoint: /api/v1/user-events
// -------------------------------------------------------------
app.post('/api/v1/user-events', (req, res) => {
  const { type, detail, timestamp } = req.body;
  console.log(`👤 EVENTO DE USUARIO [${type}]: ${detail}`);
  res.status(200).json({ status: 'ok' });
});

// Iniciar servidor
app.listen(3000, () => {
  console.log('Server running on http://localhost:3000');
});


