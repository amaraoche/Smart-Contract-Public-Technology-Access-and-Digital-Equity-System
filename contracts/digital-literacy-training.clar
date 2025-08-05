;; Digital Literacy Training Coordination Contract
;; Schedules computer and internet skills classes

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u300))
(define-constant ERR-CLASS-NOT-FOUND (err u301))
(define-constant ERR-INSTRUCTOR-NOT-FOUND (err u302))
(define-constant ERR-INVALID-INPUT (err u303))
(define-constant ERR-CLASS-FULL (err u304))
(define-constant ERR-ALREADY-ENROLLED (err u305))
(define-constant ERR-NOT-ENROLLED (err u306))

;; Data Variables
(define-data-var next-class-id uint u1)
(define-data-var next-instructor-id uint u1)
(define-data-var next-enrollment-id uint u1)

;; Data Maps
(define-map training-classes
  { class-id: uint }
  {
    title: (string-ascii 100),
    description: (string-ascii 500),
    instructor-id: uint,
    location: (string-ascii 200),
    start-date: uint,
    end-date: uint,
    max-students: uint,
    current-enrollment: uint,
    skill-level: (string-ascii 20),
    status: (string-ascii 20)
  }
)

(define-map instructors
  { instructor-id: uint }
  {
    name: (string-ascii 100),
    email: (string-ascii 100),
    specialties: (string-ascii 200),
    certification-level: (string-ascii 50),
    active: bool,
    total-classes-taught: uint
  }
)

(define-map class-enrollments
  { enrollment-id: uint }
  {
    student: principal,
    class-id: uint,
    enrolled-at: uint,
    attendance-count: uint,
    completed: bool,
    completion-date: (optional uint),
    certificate-issued: bool
  }
)

(define-map student-enrollments
  { student: principal, class-id: uint }
  { enrollment-id: uint }
)

(define-map program-coordinators
  { coordinator: principal }
  { authorized: bool }
)

;; Authorization Functions
(define-private (is-contract-owner)
  (is-eq tx-sender CONTRACT-OWNER)
)

(define-private (is-program-coordinator (coordinator principal))
  (default-to false (get authorized (map-get? program-coordinators { coordinator: coordinator })))
)

;; Administrative Functions
(define-public (add-program-coordinator (coordinator principal))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (ok (map-set program-coordinators { coordinator: coordinator } { authorized: true }))
  )
)

(define-public (remove-program-coordinator (coordinator principal))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (ok (map-delete program-coordinators { coordinator: coordinator }))
  )
)

;; Instructor Management Functions
(define-public (register-instructor
  (name (string-ascii 100))
  (email (string-ascii 100))
  (specialties (string-ascii 200))
  (certification-level (string-ascii 50)))
  (let
    (
      (instructor-id (var-get next-instructor-id))
    )
    (asserts! (or (is-contract-owner) (is-program-coordinator tx-sender)) ERR-NOT-AUTHORIZED)
    (asserts! (> (len name) u0) ERR-INVALID-INPUT)
    (asserts! (> (len email) u0) ERR-INVALID-INPUT)

    (map-set instructors
      { instructor-id: instructor-id }
      {
        name: name,
        email: email,
        specialties: specialties,
        certification-level: certification-level,
        active: true,
        total-classes-taught: u0
      }
    )

    (var-set next-instructor-id (+ instructor-id u1))

    (print { event: "instructor-registered", instructor-id: instructor-id, name: name })
    (ok instructor-id)
  )
)

(define-public (update-instructor-status (instructor-id uint) (active bool))
  (let
    (
      (instructor-data (unwrap! (map-get? instructors { instructor-id: instructor-id }) ERR-INSTRUCTOR-NOT-FOUND))
    )
    (asserts! (or (is-contract-owner) (is-program-coordinator tx-sender)) ERR-NOT-AUTHORIZED)

    (map-set instructors
      { instructor-id: instructor-id }
      (merge instructor-data { active: active })
    )

    (print { event: "instructor-status-updated", instructor-id: instructor-id, active: active })
    (ok true)
  )
)

;; Class Management Functions
(define-public (create-class
  (title (string-ascii 100))
  (description (string-ascii 500))
  (instructor-id uint)
  (location (string-ascii 200))
  (start-date uint)
  (end-date uint)
  (max-students uint)
  (skill-level (string-ascii 20)))
  (let
    (
      (class-id (var-get next-class-id))
      (instructor-data (unwrap! (map-get? instructors { instructor-id: instructor-id }) ERR-INSTRUCTOR-NOT-FOUND))
    )
    (asserts! (or (is-contract-owner) (is-program-coordinator tx-sender)) ERR-NOT-AUTHORIZED)
    (asserts! (> (len title) u0) ERR-INVALID-INPUT)
    (asserts! (> (len location) u0) ERR-INVALID-INPUT)
    (asserts! (< start-date end-date) ERR-INVALID-INPUT)
    (asserts! (> max-students u0) ERR-INVALID-INPUT)
    (asserts! (get active instructor-data) ERR-INSTRUCTOR-NOT-FOUND)

    (map-set training-classes
      { class-id: class-id }
      {
        title: title,
        description: description,
        instructor-id: instructor-id,
        location: location,
        start-date: start-date,
        end-date: end-date,
        max-students: max-students,
        current-enrollment: u0,
        skill-level: skill-level,
        status: "scheduled"
      }
    )

    (var-set next-class-id (+ class-id u1))

    (print { event: "class-created", class-id: class-id, title: title, instructor-id: instructor-id })
    (ok class-id)
  )
)

(define-public (update-class-status (class-id uint) (status (string-ascii 20)))
  (let
    (
      (class-data (unwrap! (map-get? training-classes { class-id: class-id }) ERR-CLASS-NOT-FOUND))
    )
    (asserts! (or (is-contract-owner) (is-program-coordinator tx-sender)) ERR-NOT-AUTHORIZED)

    (map-set training-classes
      { class-id: class-id }
      (merge class-data { status: status })
    )

    (print { event: "class-status-updated", class-id: class-id, status: status })
    (ok true)
  )
)

;; Student Enrollment Functions
(define-public (enroll-in-class (class-id uint))
  (let
    (
      (class-data (unwrap! (map-get? training-classes { class-id: class-id }) ERR-CLASS-NOT-FOUND))
      (enrollment-id (var-get next-enrollment-id))
      (existing-enrollment (map-get? student-enrollments { student: tx-sender, class-id: class-id }))
    )
    (asserts! (is-none existing-enrollment) ERR-ALREADY-ENROLLED)
    (asserts! (< (get current-enrollment class-data) (get max-students class-data)) ERR-CLASS-FULL)
    (asserts! (is-eq (get status class-data) "scheduled") ERR-INVALID-INPUT)

    (map-set class-enrollments
      { enrollment-id: enrollment-id }
      {
        student: tx-sender,
        class-id: class-id,
        enrolled-at: block-height,
        attendance-count: u0,
        completed: false,
        completion-date: none,
        certificate-issued: false
      }
    )

    (map-set student-enrollments
      { student: tx-sender, class-id: class-id }
      { enrollment-id: enrollment-id }
    )

    (map-set training-classes
      { class-id: class-id }
      (merge class-data {
        current-enrollment: (+ (get current-enrollment class-data) u1)
      })
    )

    (var-set next-enrollment-id (+ enrollment-id u1))

    (print { event: "student-enrolled", enrollment-id: enrollment-id, student: tx-sender, class-id: class-id })
    (ok enrollment-id)
  )
)

(define-public (record-attendance (enrollment-id uint))
  (let
    (
      (enrollment-data (unwrap! (map-get? class-enrollments { enrollment-id: enrollment-id }) ERR-NOT-ENROLLED))
    )
    (asserts! (or (is-contract-owner) (is-program-coordinator tx-sender)) ERR-NOT-AUTHORIZED)

    (map-set class-enrollments
      { enrollment-id: enrollment-id }
      (merge enrollment-data {
        attendance-count: (+ (get attendance-count enrollment-data) u1)
      })
    )

    (print { event: "attendance-recorded", enrollment-id: enrollment-id })
    (ok true)
  )
)

(define-public (mark-completion (enrollment-id uint))
  (let
    (
      (enrollment-data (unwrap! (map-get? class-enrollments { enrollment-id: enrollment-id }) ERR-NOT-ENROLLED))
      (class-data (unwrap! (map-get? training-classes { class-id: (get class-id enrollment-data) }) ERR-CLASS-NOT-FOUND))
      (instructor-data (unwrap! (map-get? instructors { instructor-id: (get instructor-id class-data) }) ERR-INSTRUCTOR-NOT-FOUND))
    )
    (asserts! (or (is-contract-owner) (is-program-coordinator tx-sender)) ERR-NOT-AUTHORIZED)
    (asserts! (not (get completed enrollment-data)) ERR-INVALID-INPUT)

    (map-set class-enrollments
      { enrollment-id: enrollment-id }
      (merge enrollment-data {
        completed: true,
        completion-date: (some block-height),
        certificate-issued: true
      })
    )

    (map-set instructors
      { instructor-id: (get instructor-id class-data) }
      (merge instructor-data {
        total-classes-taught: (+ (get total-classes-taught instructor-data) u1)
      })
    )

    (print { event: "course-completed", enrollment-id: enrollment-id, student: (get student enrollment-data) })
    (ok true)
  )
)

;; Read-only Functions
(define-read-only (get-class (class-id uint))
  (map-get? training-classes { class-id: class-id })
)

(define-read-only (get-instructor (instructor-id uint))
  (map-get? instructors { instructor-id: instructor-id })
)

(define-read-only (get-enrollment (enrollment-id uint))
  (map-get? class-enrollments { enrollment-id: enrollment-id })
)

(define-read-only (get-student-enrollment (student principal) (class-id uint))
  (match (map-get? student-enrollments { student: student, class-id: class-id })
    enrollment-record (map-get? class-enrollments { enrollment-id: (get enrollment-id enrollment-record) })
    none
  )
)

(define-read-only (get-available-classes)
  (ok {
    next-class-id: (var-get next-class-id),
    message: "Use get-class with IDs 1 through next-class-id to view available classes"
  })
)
