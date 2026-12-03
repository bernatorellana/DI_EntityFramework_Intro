# Introducció a Entity Framework Core amb MySQL (C# · .NET 10)

> **Objectiu.** Aprendre a accedir a una base de dades MySQL des de C# amb **Entity Framework Core (EF Core)**, primer partint d'una base de dades existent (**Database First**) i després generant-la a partir del codi (**Code First**).
>
> **Domini d'exemple:** una biblioteca amb *autors*, *llibres*, *socis* i *préstecs*.
>
> Tot el codi fa servir `async`/`await` des del principi.

---

## Índex

1. [Què és un ORM i què aporta EF Core](#1-què-és-un-orm-i-què-aporta-ef-core)
2. [Elecció del proveïdor MySQL i de les versions](#2-elecció-del-proveïdor-mysql-i-de-les-versions)
3. [La base de dades d'exemple](#3-la-base-de-dades-dexemple)
4. [Creació del projecte i instal·lació dels paquets NuGet](#4-creació-del-projecte-i-installació-dels-paquets-nuget)
5. [Database First: generar el model a partir de la BD](#5-database-first-generar-el-model-a-partir-de-la-bd)
6. [Supervivència amb `async` / `await` (i esdeveniments WPF)](#6-supervivència-amb-async--await-i-esdeveniments-wpf)
7. [Operacions bàsiques (CRUD)](#7-operacions-bàsiques-crud)
8. [Consultes amb relacions (joins) i condicions](#8-consultes-amb-relacions-joins-i-condicions)
9. [Transaccions i concurrència](#9-transaccions-i-concurrència)
10. [Code First: generar la BD a partir del codi](#10-code-first-generar-la-bd-a-partir-del-codi)
11. [Database First vs Code First](#11-database-first-vs-code-first)
12. [Errors típics](#12-errors-típics)
13. [Exercicis proposats](#13-exercicis-proposats)

---

## 1. Què és un ORM i què aporta EF Core

Amb ADO.NET "a mà" escrivim el SQL com a text i convertim cada fila a objecte nosaltres mateixos:

```csharp
// ADO.NET clàssic (només per comparar)
using var cmd = new MySqlCommand("SELECT id, titol FROM llibre WHERE genere = @g", conn);
cmd.Parameters.AddWithValue("@g", "Fantasia");
using var reader = await cmd.ExecuteReaderAsync();
while (await reader.ReadAsync())
{
    var llibre = new Llibre { Id = reader.GetInt32(0), Titol = reader.GetString(1) };
    // ...
}
```

Un **ORM** (*Object-Relational Mapper*) fa aquesta traducció automàticament en els dos sentits:

```csharp
// EF Core
var llibres = await db.Llibres.Where(l => l.Genere == "Fantasia").ToListAsync();
```

EF Core tradueix l'expressió LINQ a SQL, l'executa i retorna objectes `Llibre`.

### Conceptes clau

| Concepte | Què és |
|---|---|
| **Entitat** | Classe C# que representa una taula (`Llibre` ↔ `llibre`). Cada instància és una fila. |
| **`DbContext`** | La "sessió" amb la BD. Conté els `DbSet`, fa les consultes i guarda els canvis. |
| **`DbSet<T>`** | Representa una taula. És el punt de partida de les consultes (`db.Llibres`). |
| **Propietat de navegació** | Propietat que apunta a una altra entitat (`prestec.Soci`, `llibre.Autors`). Representa una FK. |
| **Proveïdor** | Paquet que adapta EF Core a un SGBD concret (MySQL, SQL Server, PostgreSQL…). |
| **Change tracker** | Mecanisme del `DbContext` que recorda quins objectes ha carregat i què hi has canviat. |

### Avantatges i inconvenients (per debatre)

| A favor | En contra |
|---|---|
| Menys codi repetitiu, i tipat fort (els errors de noms surten en compilar) | El SQL generat no sempre és l'òptim; cal saber-lo mirar |
| Consultes parametritzades automàticament (protecció contra injecció SQL) | Corba d'aprenentatge: tracking, càrrega de relacions, cicle de vida del context |
| Canviar de SGBD és relativament fàcil | És fàcil escriure codi que fa moltes consultes sense adonar-se'n (problema N+1, §8.2) |
| Migracions de l'esquema versionades (Code First) | Amaga el SQL: si no saps SQL, no entendràs per què va lent |

---

## 2. Elecció del proveïdor MySQL i de les versions

EF Core no parla directament amb MySQL; necessita un **proveïdor**. Hi ha dues opcions principals:

| | **Pomelo.EntityFrameworkCore.MySql** | **MySql.EntityFrameworkCore** (Oracle) |
|---|---|---|
| Qui el manté | Comunitat (Pomelo Foundation), llicència MIT | Oracle (el fabricant de MySQL) |
| Connector de baix nivell | **MySqlConnector** | MySql.Data (Connector/NET) |
| Versió d'EF Core suportada (desembre 2026) | **Fins a EF Core 9** | Fins a EF Core 10 |
| Ús a la comunitat i documentació | El més utilitzat amb diferència | Menys utilitzat |

### Per què fem servir Pomelo (i no el proveïdor d'Oracle)

1. **Asincronia de debò.** Treballarem amb `async`/`await` des del primer dia. Pomelo es basa en *MySqlConnector*, que implementa l'E/S asíncrona fins al nivell més baix. Els proveïdors basats en *MySql.Data* d'Oracle han fet històricament E/S **síncrona** per sota dels mètodes `...Async`: el codi té aspecte asíncron però el fil queda bloquejat igualment. En una aplicació WPF això és justament el que volem evitar.
2. **És l'estàndard de facto.** La majoria d'exemples, preguntes a Stack Overflow, tutorials i integracions (per exemple .NET Aspire) fan servir Pomelo. Quan un alumne busqui un error, trobarà respostes per a Pomelo.
3. **Maduresa en scaffolding i traducció de consultes.** Pomelo té més recorregut tant en el *reverse engineering* (Database First) com en la traducció de LINQ a SQL de MySQL. El proveïdor d'Oracle té fama de tenir més problemes en aquests punts.
4. **Llicència.** Pomelo i MySqlConnector són MIT. Connector/NET d'Oracle és GPLv2 amb una excepció per a FOSS. Per a pràctiques no importa, però és bo saber-ho.

**Contrapartida (cal ser honestos):** l'avantatge real del proveïdor d'Oracle és que **ja suporta EF Core 10**, i Pomelo no.

### La conseqüència: .NET 10 + EF Core **9**

El paquet `Pomelo.EntityFrameworkCore.MySql` 9.0.0 (la darrera versió publicada) només accepta **EF Core 9.0.x**. Per tant:

- El projecte serà **.NET 10** (`net10.0`).
- **Tots** els paquets `Microsoft.EntityFrameworkCore.*` han de ser de la versió **9.0.x**. EF Core 9 funciona sense problemes sobre .NET 10.
- Si per error s'afegeix un paquet EF Core 10, apareixen els errors **NU1107** o **NU1608**. **No els silencieu**: l'aplicació petarà en arrencar. La solució és tornar a posar la versió 9.0.x.

> ⚠️ **Atenció:** EF Core 9 va arribar al final del seu suport oficial el **10 de novembre de 2026**. Per a una pràctica no és cap problema (l'API que aprendrem és la mateixa a EF Core 10), però **no és la configuració que faríem servir en producció**. Si Pomelo no publica aviat la versió per a EF 10, les alternatives són el *fork* `Microting.EntityFrameworkCore.MySql` 10.x, que manté l'API de Pomelo però canvia els namespaces, o el proveïdor d'Oracle.

---

## 3. La base de dades d'exemple

### Model

![Esquema relacional de la BD biblioteca](biblioteca_er.png)

| Taula | Contingut | Relacions |
|---|---|---|
| `autor` | Autors | N-M amb `llibre` (via `llibre_autor`) |
| `llibre` | Títols i nombre d'exemplars | N-M amb `autor`, 1-N amb `prestec` |
| `llibre_autor` | Taula d'unió (només dues FK) | — |
| `soci` | Usuaris de la biblioteca | 1-N amb `prestec` |
| `prestec` | Préstecs. `data_retorn = NULL` ⇒ préstec actiu | N-1 amb `llibre` i amb `soci` |

Detalls que farem servir al llarg del tutorial:

- `llibre` té una restricció `CHECK` que obliga que `exemplars_disponibles` estigui entre 0 i `exemplars_totals`.
- `prestec` té les FK amb `ON DELETE RESTRICT`: no es pot esborrar un soci o un llibre que tingui historial.
- L'autora *Montserrat Roig* no té cap llibre i el soci *Pau Mas* no té cap préstec. Ens serviran per als *left joins*.
- *Bons auguris* té **dos** autors (relació N-M).

### Guió SQL

El fitxer **`biblioteca.sql`** acompanya aquest tutorial. Es pot executar tantes vegades com calgui: esborra i recrea la BD, i per tant també serveix per **reiniciar les dades** després de fer proves.

Executeu-lo com a `root` (o un usuari amb permisos per crear usuaris), des de Workbench o amb:

```bash
mysql -u root -p < biblioteca.sql
```

A més de la BD, el guió crea l'usuari de l'aplicació `biblio_app` / `biblio_pwd`, amb permisos sobre `biblioteca` (Database First) i `biblioteca_cf` (Code First). **Des del codi no farem servir mai `root`.**

<details>
<summary>Contingut complet de <code>biblioteca.sql</code></summary>

```sql
DROP DATABASE IF EXISTS biblioteca;
CREATE DATABASE biblioteca
    CHARACTER SET utf8mb4
    COLLATE utf8mb4_0900_ai_ci;

USE biblioteca;

CREATE USER IF NOT EXISTS 'biblio_app'@'localhost' IDENTIFIED BY 'biblio_pwd';
GRANT ALL PRIVILEGES ON biblioteca.*    TO 'biblio_app'@'localhost';
GRANT ALL PRIVILEGES ON biblioteca_cf.* TO 'biblio_app'@'localhost';
FLUSH PRIVILEGES;

CREATE TABLE autor (
    id              INT AUTO_INCREMENT PRIMARY KEY,
    nom             VARCHAR(100) NOT NULL,
    cognoms         VARCHAR(150) NOT NULL,
    nacionalitat    VARCHAR(50)  NULL,
    any_naixement   INT          NULL
);

CREATE TABLE llibre (
    id                     INT AUTO_INCREMENT PRIMARY KEY,
    isbn                   VARCHAR(17)  NOT NULL,
    titol                  VARCHAR(200) NOT NULL,
    any_publicacio         INT          NULL,
    genere                 VARCHAR(50)  NOT NULL,
    exemplars_totals       INT          NOT NULL,
    exemplars_disponibles  INT          NOT NULL,
    CONSTRAINT uq_llibre_isbn UNIQUE (isbn),
    CONSTRAINT chk_llibre_exemplars
        CHECK (exemplars_disponibles BETWEEN 0 AND exemplars_totals)
);

CREATE TABLE llibre_autor (
    llibre_id  INT NOT NULL,
    autor_id   INT NOT NULL,
    PRIMARY KEY (llibre_id, autor_id),
    CONSTRAINT fk_la_llibre FOREIGN KEY (llibre_id)
        REFERENCES llibre(id) ON DELETE CASCADE,
    CONSTRAINT fk_la_autor  FOREIGN KEY (autor_id)
        REFERENCES autor(id)  ON DELETE CASCADE
);

CREATE TABLE soci (
    id          INT AUTO_INCREMENT PRIMARY KEY,
    num_carnet  VARCHAR(10)  NOT NULL,
    nom         VARCHAR(100) NOT NULL,
    cognoms     VARCHAR(150) NOT NULL,
    email       VARCHAR(150) NULL,
    data_alta   DATETIME     NOT NULL,
    CONSTRAINT uq_soci_carnet UNIQUE (num_carnet)
);

CREATE TABLE prestec (
    id            INT AUTO_INCREMENT PRIMARY KEY,
    llibre_id     INT      NOT NULL,
    soci_id       INT      NOT NULL,
    data_prestec  DATETIME NOT NULL,
    data_limit    DATETIME NOT NULL,
    data_retorn   DATETIME NULL,
    CONSTRAINT fk_prestec_llibre FOREIGN KEY (llibre_id)
        REFERENCES llibre(id) ON DELETE RESTRICT,
    CONSTRAINT fk_prestec_soci   FOREIGN KEY (soci_id)
        REFERENCES soci(id)   ON DELETE RESTRICT
);

INSERT INTO autor (id, nom, cognoms, nacionalitat, any_naixement) VALUES
 (1, 'Mercè',     'Rodoreda', 'Catalana',     1908),
 (2, 'Jaume',     'Cabré',    'Catalana',     1947),
 (3, 'Ursula K.', 'Le Guin',  'Estatunidenca',1929),
 (4, 'Isaac',     'Asimov',   'Estatunidenca',1920),
 (5, 'Terry',     'Pratchett','Britànica',    1948),
 (6, 'Neil',      'Gaiman',   'Britànica',    1960),
 (7, 'Montserrat','Roig',     'Catalana',     1946);

INSERT INTO llibre (id, isbn, titol, any_publicacio, genere, exemplars_totals, exemplars_disponibles) VALUES
 (1, '978-0-0000-0001-1', 'La plaça del Diamant', 1962, 'Novel·la',       3, 2),
 (2, '978-0-0000-0002-2', 'Jo confesso',          2011, 'Novel·la',       2, 2),
 (3, '978-0-0000-0003-3', 'Les veus del Pamano',  2004, 'Novel·la',       1, 0),
 (4, '978-0-0000-0004-4', 'Un mag de Terramar',   1968, 'Fantasia',       2, 1),
 (5, '978-0-0000-0005-5', 'Els desposseïts',      1974, 'Ciència-ficció', 1, 1),
 (6, '978-0-0000-0006-6', 'Jo, robot',            1950, 'Ciència-ficció', 2, 1),
 (7, '978-0-0000-0007-7', 'Fundació',             1951, 'Ciència-ficció', 2, 2),
 (8, '978-0-0000-0008-8', 'Bons auguris',         1990, 'Fantasia',       1, 1),
 (9, '978-0-0000-0009-9', 'Mort',                 1987, 'Fantasia',       1, 1);

INSERT INTO llibre_autor (llibre_id, autor_id) VALUES
 (1, 1), (2, 2), (3, 2), (4, 3), (5, 3), (6, 4), (7, 4),
 (8, 5), (8, 6),
 (9, 5);

INSERT INTO soci (id, num_carnet, nom, cognoms, email, data_alta) VALUES
 (1, 'S0001', 'Laia',  'Puig Serra',   'laia@example.com',  '2025-09-15 10:00:00'),
 (2, 'S0002', 'Marc',  'Vidal Roca',   'marc@example.com',  '2025-10-01 17:30:00'),
 (3, 'S0003', 'Núria', 'Ferrer Soler', NULL,                '2026-01-20 12:15:00'),
 (4, 'S0004', 'Pau',   'Mas Costa',    'pau@example.com',   '2026-03-03 09:45:00');

INSERT INTO prestec (id, llibre_id, soci_id, data_prestec, data_limit, data_retorn) VALUES
 (1, 1, 1, '2026-10-01 11:00:00', '2026-10-22 23:59:59', '2026-10-20 18:00:00'),
 (2, 4, 1, '2026-11-20 16:00:00', '2026-12-11 23:59:59', NULL),
 (3, 3, 2, '2026-11-02 10:30:00', '2026-11-23 23:59:59', NULL),
 (4, 6, 3, '2026-11-15 12:00:00', '2026-12-06 23:59:59', NULL),
 (5, 8, 2, '2026-09-10 17:00:00', '2026-10-01 23:59:59', '2026-09-28 19:00:00'),
 (6, 1, 3, '2026-11-25 18:30:00', '2026-12-16 23:59:59', NULL);
```

</details>

---

## 4. Creació del projecte i instal·lació dels paquets NuGet

Treballarem amb una **aplicació de consola**. D'aquesta manera EF queda aïllat de la interfície; un cop entès, el codi d'accés a dades es pot moure tal qual a una capa DAO d'una aplicació WPF.

### 4.1 Crear el projecte

```bash
dotnet new console -n BibliotecaEF -f net10.0
cd BibliotecaEF
```

(Amb Visual Studio: *Nou projecte → Aplicació de consola → .NET 10*.)

### 4.2 Paquets necessaris

| Paquet | Per a què serveix | Versió |
|---|---|---|
| `Pomelo.EntityFrameworkCore.MySql` | Proveïdor MySQL (porta EF Core com a dependència) | **9.0.0** |
| `MySqlConnector` | Connector de baix nivell que fa servir Pomelo. El referenciem explícitament per corregir una vulnerabilitat (vegeu la nota) | **2.6.1** o superior |
| `Microsoft.EntityFrameworkCore.Design` | Necessari per a les eines de *scaffolding* i migracions | **9.0.x** |
| `Microsoft.Extensions.Configuration.Json` | Llegir la cadena de connexió d'un `appsettings.json` | 9.0.x |
| `Microsoft.EntityFrameworkCore.Tools` | *Només* si useu la Consola del Gestor de Paquets de Visual Studio | 9.0.x |

La manera més segura d'evitar barrejar versions és **editar el `.csproj` directament**:

```xml
<Project Sdk="Microsoft.NET.Sdk">

  <PropertyGroup>
    <OutputType>Exe</OutputType>
    <TargetFramework>net10.0</TargetFramework>
    <ImplicitUsings>enable</ImplicitUsings>
    <Nullable>enable</Nullable>
  </PropertyGroup>

  <ItemGroup>
    <!-- Proveïdor MySQL. Arrossega EF Core 9 -->
    <PackageReference Include="Pomelo.EntityFrameworkCore.MySql" Version="9.0.0" />

    <!-- Dependència transitiva de Pomelo, referenciada explícitament per pujar-la
         a una versió sense la vulnerabilitat GHSA-473q-m89c-ghf8 (afecta < 2.6.1) -->
    <PackageReference Include="MySqlConnector" Version="2.6.1" />

    <!-- Eines de disseny (scaffold / migracions). Ha de ser 9.0.x, MAI 10.x -->
    <PackageReference Include="Microsoft.EntityFrameworkCore.Design" Version="9.0.*">
      <PrivateAssets>all</PrivateAssets>
      <IncludeAssets>runtime; build; native; contentfiles; analyzers; buildtransitive</IncludeAssets>
    </PackageReference>

    <!-- Lectura de appsettings.json -->
    <PackageReference Include="Microsoft.Extensions.Configuration.Json" Version="9.0.*" />
  </ItemGroup>

  <ItemGroup>
    <!-- Copia appsettings.json a la carpeta de sortida (bin/...) -->
    <None Update="appsettings.json" CopyToOutputDirectory="PreserveNewest" />
  </ItemGroup>

</Project>
```

```bash
dotnet restore
```

> 🔒 **Per què referenciem `MySqlConnector` si ja el porta Pomelo?** Pomelo 9.0.0 només exigeix MySqlConnector **2.4.0 o superior**, i NuGet instal·la la mínima: la 2.4.0. Aquesta versió té una vulnerabilitat de gravetat moderada ([GHSA-473q-m89c-ghf8](https://github.com/advisories/GHSA-473q-m89c-ghf8)), i Visual Studio mostra l'avís. Si afegim el paquet directament amb una versió corregida, NuGet fa servir aquesta en lloc de la transitiva. És la manera estàndard de corregir una dependència transitiva sense canviar res més del projecte.
>
> Per veure quines dependències tenen vulnerabilitats conegudes: `dotnet list package --vulnerable --include-transitive`.

> 💡 `9.0.*` vol dir "la darrera 9.0.x". És còmode, però dos alumnes que restaurin en dies diferents poden tenir versions de pegat diferents. Si voleu reproductibilitat exacta, poseu una versió concreta (la que mostri el Gestor de NuGet com a darrera 9.0.x).
>
> **Amb el Gestor de NuGet de Visual Studio:** a cada paquet `Microsoft.EntityFrameworkCore.*` cal **triar manualment una versió 9.0.x** al desplegable, perquè per defecte proposa la 10.

### 4.3 L'eina de línia d'ordres `dotnet ef`

```bash
dotnet tool install --global dotnet-ef --version "9.0.*"
dotnet ef --version
```

Si ja la teniu instal·lada en una altra versió: `dotnet tool update --global dotnet-ef --version "9.0.*"`.

> **Alternativa a Visual Studio:** *Eines → Gestor de paquets NuGet → Consola*, amb el paquet `Microsoft.EntityFrameworkCore.Tools` instal·lat. Les ordres equivalents són `Scaffold-DbContext`, `Add-Migration` i `Update-Database`. En aquest tutorial farem servir sempre `dotnet ef` perquè funciona igual en qualsevol IDE i sistema operatiu.

### 4.4 La cadena de connexió: `appsettings.json`

Creeu un fitxer `appsettings.json` a l'arrel del projecte:

```json
{
  "ConnectionStrings": {
    "Biblioteca":   "Server=localhost;Port=3306;Database=biblioteca;User ID=biblio_app;Password=biblio_pwd;",
    "BibliotecaCF": "Server=localhost;Port=3306;Database=biblioteca_cf;User ID=biblio_app;Password=biblio_pwd;"
  },
  "MostrarSql": true
}
```

> 🔒 **Per què no la posem al codi?** Una contrasenya escrita en un `.cs` acaba al repositori Git i a l'executable. En un projecte real, el `appsettings.json` amb credencials no es puja al repositori: s'afegeix al `.gitignore` o es fan servir *user secrets* / variables d'entorn.

---

## 5. Database First: generar el model a partir de la BD

A **Database First** la BD ja existeix (l'ha dissenyat un DBA, o és d'una aplicació anterior) i demanem a EF que **generi les classes C#** a partir de l'esquema. Aquest procés s'anomena *scaffolding* o *reverse engineering*.

### 5.1 L'ordre de scaffold

Des de la carpeta del projecte:

```ps
dotnet ef dbcontext scaffold  "Server=localhost;Port=3306;Database=biblioteca;User ID=biblio_app;Password=biblio_pwd;"  Pomelo.EntityFrameworkCore.MySql    --output-dir Models  --context-dir Data  --context BibliotecaContext  --no-onconfiguring

```

(A Windows amb `cmd`, poseu-ho tot en una sola línia o substituïu `\` per `^`.)

| Opció | Significat |
|---|---|
| *cadena de connexió* | On és la BD que volem llegir |
| `Pomelo.EntityFrameworkCore.MySql` | Proveïdor a utilitzar |
| `--output-dir Models` | Carpeta de les entitats |
| `--context-dir Data` | Carpeta del `DbContext` |
| `--context BibliotecaContext` | Nom de la classe de context |
| `--no-onconfiguring` | **No** escriguis la cadena de connexió dins del codi generat (la llegirem d'`appsettings.json`) |
| `--tables autor --tables llibre` | *(opcional)* Només algunes taules |
| `--data-annotations` | *(opcional)* Configuració amb atributs en lloc de Fluent API |
| `--no-pluralize` | *(opcional)* No pluralitzar ni singularitzar noms |
| `--force` | Sobreescriure fitxers ja generats (per tornar a fer scaffold) |

### 5.2 Què es genera

```
BibliotecaEF/
├── Data/
│   └── BibliotecaContext.cs
├── Models/
│   ├── Autor.cs
│   ├── Llibre.cs
│   ├── Prestec.cs
│   └── Soci.cs
├── appsettings.json
└── Program.cs
```

Fixeu-vos que **no hi ha cap classe `LlibreAutor`**: com que la taula d'unió només té les dues FK, EF la tracta com una relació N-M directa (`llibre.Autors` i `autor.Llibres`).

**Entitats** (el codi pot variar lleugerament):

```csharp
// Models/Llibre.cs
namespace BibliotecaEF.Models;

public partial class Llibre
{
    public int Id { get; set; }
    public string Isbn { get; set; } = null!;
    public string Titol { get; set; } = null!;
    public int? AnyPublicacio { get; set; }          // NULL a la BD → int?
    public string Genere { get; set; } = null!;
    public int ExemplarsTotals { get; set; }
    public int ExemplarsDisponibles { get; set; }

    // Navegacions
    public virtual ICollection<Prestec> Prestecs { get; set; } = new List<Prestec>();   // 1-N
    public virtual ICollection<Autor> Autors { get; set; } = new List<Autor>();         // N-M
}
```

```csharp
// Models/Prestec.cs
namespace BibliotecaEF.Models;

public partial class Prestec
{
    public int Id { get; set; }
    public int LlibreId { get; set; }                // FK
    public int SociId { get; set; }                  // FK
    public DateTime DataPrestec { get; set; }
    public DateTime DataLimit { get; set; }
    public DateTime? DataRetorn { get; set; }        // NULL = actiu

    public virtual Llibre Llibre { get; set; } = null!;   // N-1
    public virtual Soci Soci { get; set; } = null!;       // N-1
}
```

Observacions per comentar a classe:

- `snake_case` (`any_publicacio`) es converteix en `PascalCase` (`AnyPublicacio`).
- Les columnes `NULL` esdevenen tipus anul·lables (`int?`, `DateTime?`, `string?`).
- `= null!` diu al compilador "confia en mi, EF ho omplirà". És el preu de tenir `Nullable` activat.
- Cada FK genera **dues** propietats: el valor (`SociId`) i la navegació (`Soci`).
- Les col·leccions s'inicialitzen buides (`new List<...>()`). Això té una conseqüència important que veurem a §8.1.

> ⚠️ **Noms en català i pluralitzador anglès.** EF pluralitza els noms dels `DbSet` amb regles de l'**anglès** (`autor` → `Autors`, `soci` → `Socis`). En aquest tutorial suposem `Autors`, `Llibres`, `Socis` i `Prestecs`. **Comproveu els noms del vostre `BibliotecaContext.cs`**: si n'hi ha algun d'estrany, el podeu renombrar o tornar a fer scaffold amb `--no-pluralize`.

**El context** (resumit):

```csharp
// Data/BibliotecaContext.cs
public partial class BibliotecaContext : DbContext
{
    // Amb --no-onconfiguring NOMÉS es genera aquest constructor (el sense paràmetres l'afegirem nosaltres a §5.3)
    public BibliotecaContext(DbContextOptions<BibliotecaContext> options) : base(options) { }

    public virtual DbSet<Autor> Autors { get; set; }
    public virtual DbSet<Llibre> Llibres { get; set; }
    public virtual DbSet<Prestec> Prestecs { get; set; }
    public virtual DbSet<Soci> Socis { get; set; }

    protected override void OnModelCreating(ModelBuilder modelBuilder)
    {
        modelBuilder
            .UseCollation("utf8mb4_0900_ai_ci")
            .HasCharSet("utf8mb4");

        modelBuilder.Entity<Llibre>(entity =>
        {
            entity.HasKey(e => e.Id).HasName("PRIMARY");
            entity.ToTable("llibre");
            entity.HasIndex(e => e.Isbn, "uq_llibre_isbn").IsUnique();
            entity.Property(e => e.Titol).HasMaxLength(200).HasColumnName("titol");
            // ...

            // Relació N-M a través de llibre_autor
            entity.HasMany(d => d.Autors).WithMany(p => p.Llibres)
                .UsingEntity<Dictionary<string, object>>(
                    "LlibreAutor",
                    r => r.HasOne<Autor>().WithMany().HasForeignKey("AutorId"),
                    l => l.HasOne<Llibre>().WithMany().HasForeignKey("LlibreId"),
                    j => { j.ToTable("llibre_autor"); /* ... */ });
        });

        modelBuilder.Entity<Prestec>(entity =>
        {
            // ...
            entity.HasOne(d => d.Soci).WithMany(p => p.Prestecs)
                .HasForeignKey(d => d.SociId)
                .OnDelete(DeleteBehavior.ClientSetNull)
                .HasConstraintName("fk_prestec_soci");
        });

        OnModelCreatingPartial(modelBuilder);
    }

    partial void OnModelCreatingPartial(ModelBuilder modelBuilder);
}
```

Aquesta manera de configurar el model amb codi dins d'`OnModelCreating` s'anomena **Fluent API**. Descriu a EF tot allò que no pot deduir dels noms: noms de taules i columnes, longituds, índexs, relacions…

### 5.3 Connectar el context a `appsettings.json` (classe `partial`)

Les classes generades són `partial`. **No editeu mai els fitxers generats**: si torneu a fer scaffold amb `--force`, es perdrien els canvis. En lloc d'això, afegiu el vostre codi en un **altre fitxer** de la mateixa classe parcial:

```csharp
// Data/BibliotecaContext.Config.cs   ← fitxer NOU, escrit per nosaltres
using Microsoft.EntityFrameworkCore;
using System.Diagnostics;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging;

namespace BibliotecaEF.Data;

public partial class BibliotecaContext
{
    // Constructor sense paràmetres. El scaffold amb --no-onconfiguring no el genera,
    // i el necessitem per poder fer "new BibliotecaContext()".
    public BibliotecaContext() { }

    // Es llegeix una sola vegada, la primera que es necessita
    private static readonly Lazy<IConfiguration> Config = new(() =>
        new ConfigurationBuilder()
            .SetBasePath(AppContext.BaseDirectory)
            .AddJsonFile("appsettings.json", optional: false)
            .Build());

    // Indiquem la versió del servidor explícitament.
    // (ServerVersion.AutoDetect obriria una connexió cada vegada que es crea un context.)
    private static readonly ServerVersion VersioMySql = new MySqlServerVersion(new Version(8, 0, 40));

    protected override void OnConfiguring(DbContextOptionsBuilder optionsBuilder)
    {
        if (optionsBuilder.IsConfigured) return;   // ja configurat des de fora (p. ex. tests)

        string cadena = Config.Value.GetConnectionString("Biblioteca")
            ?? throw new InvalidOperationException("Falta la cadena de connexió 'Biblioteca' a appsettings.json");

        optionsBuilder.UseMySql(cadena, VersioMySql);

        // Mostra per consola el SQL que genera EF. MOLT útil per aprendre.
        // (L'indexador retorna el valor com a string; GetValue<bool> necessitaria
        //  el paquet Microsoft.Extensions.Configuration.Binder.)
        bool mostrarSql = bool.TryParse(Config.Value["MostrarSql"], out bool valor) && valor;
        if (mostrarSql)
        {
            optionsBuilder
                .LogTo(missatge =>
                {
                    Console.WriteLine(missatge);   // aplicacions de consola
                    Debug.WriteLine(missatge);     // finestra "Sortida" de Visual Studio (WPF), en mode Debug
                }, LogLevel.Information)
                .EnableSensitiveDataLogging();   // mostra també els valors dels paràmetres (només en desenvolupament!)
        }
    }
}
```

Ara ja podem crear un context amb un simple `new BibliotecaContext()`.

> 💡 **On surt el SQL?** En una aplicació de consola, a la mateixa consola. En una aplicació **WPF** no hi ha consola i `Console.WriteLine` no es veu enlloc: el SQL surt a la finestra **Sortida** (*Output*) de Visual Studio, amb l'opció "Mostrar la salida de: Depurar", sempre que executeu en mode *Debug* amb el depurador (F5).

> ⚠️ Si el compilador diu que `BibliotecaContext` no té cap constructor sense paràmetres, és que falta el `public BibliotecaContext() { }` d'aquest fitxer. Amb `--no-onconfiguring`, el scaffold només genera el constructor que rep `DbContextOptions`.

### 5.4 Primera prova

```csharp
// Program.cs
using BibliotecaEF.Data;
using Microsoft.EntityFrameworkCore;

await using var db = new BibliotecaContext();

int numLlibres = await db.Llibres.CountAsync();
Console.WriteLine($"Hi ha {numLlibres} llibres a la biblioteca.");
```

```bash
dotnet run
```

Si teniu `MostrarSql` a `true`, veureu una cosa semblant a:

```
info: Executed DbCommand (3ms) [Parameters=[], CommandType='Text', CommandTimeout='30']
      SELECT COUNT(*)
      FROM `llibre` AS `l`
Hi ha 9 llibres a la biblioteca.
```

### 5.5 Cicle de vida del `DbContext`

- **Un context = una unitat de treball curta.** Es crea, es fa servir per a una operació (o unes quantes de relacionades) i es destrueix. D'aquí el `await using`.
- **No és *thread-safe*.** No feu dues operacions alhora sobre el mateix context: per exemple, dos `Task` llançats en paral·lel sense `await`. En una aplicació WPF, cada mètode del DAO hauria de crear el seu propi context.
- **No el guardeu com a camp estàtic** ni el feu viure tota l'aplicació: el *change tracker* aniria acumulant objectes i les dades quedarien desfasades.

---

## 6. Supervivència amb `async` / `await` (i esdeveniments WPF)

Aquest apartat és el **mínim imprescindible** per fer servir EF Core de manera asíncrona, sobretot des d'una aplicació WPF. No és una explicació completa de la programació asíncrona.

### 6.1 Per què?

Una consulta a la BD triga: milisegons en local i molt més si el servidor és remot o la consulta és pesada. Si la crida és **síncrona** (`ToList()`), el fil que la fa queda **bloquejat** esperant. En WPF aquest fil és el **fil de la interfície**: mentre espera, la finestra no es repinta i no respon als clics ("No respon").

Amb `await` el fil **no espera aturat**: queda lliure per atendre la interfície i, quan arriba la resposta de MySQL, el mètode continua just després de l'`await`.

```csharp
var llibres = db.Llibres.ToList();              // ❌ bloqueja el fil fins que respon MySQL
var llibres = await db.Llibres.ToListAsync();   // ✔ allibera el fil mentre espera
```

### 6.2 Les regles de supervivència

1. **Si un mètode fa `await`, ha de ser `async`.**
2. **Un mètode `async` retorna `Task`** (si no retorna res) **o `Task<T>`** (si retorna un `T`). Per convenció, el nom acaba en `Async`.

   ```csharp
   // Dao/LlibreDao.cs
   public static class LlibreDao
   {
       public static async Task<List<Llibre>> CercarPerGenereAsync(string genere)   // retorna List<Llibre>
       {
           await using var db = new BibliotecaContext();
           return await db.Llibres
               .AsNoTracking()
               .Where(l => l.Genere == genere)
               .OrderBy(l => l.Titol)
               .ToListAsync();
       }

       public static async Task EsborrarAsync(int id) { /* ... */ }   // no retorna res → Task
   }
   ```

3. **Qui crida un mètode `...Async` li fa `await`**, i per tant també ha de ser `async`. L'asincronia "s'encomana" cap amunt fins a l'origen: el `Main`, un esdeveniment o una comanda.
4. **Mai `.Result` ni `.Wait()`.** Converteixen l'operació en síncrona (es perd tot l'avantatge) i **en WPF poden penjar l'aplicació per sempre** (*deadlock*): el fil de la UI espera la tasca, i la tasca espera tornar al fil de la UI.

   ```csharp
   var llibres = CercarPerGenereAsync("Fantasia").Result;   // ❌ en WPF: aplicació penjada
   var llibres = await CercarPerGenereAsync("Fantasia");    // ✔
   ```

5. **No us oblideu l'`await`.** Sense `await`, la tasca s'engega però el codi continua sense esperar-la. Les excepcions es perden, i si després es fa una altra operació amb el mateix context surt l'error *"A second operation was started on this context"*. El compilador avisa amb el *warning* **CS4014**: no l'ignoreu.
6. **`async void` només als gestors d'esdeveniments** (`Loaded`, `Click`…). A la resta de llocs, sempre `async Task`.

### 6.3 En una aplicació de consola

El `Program.cs` amb *top-level statements* ja accepta `await` directament:

```csharp
// Program.cs
using BibliotecaEF.Exemples;

await Lectura.ExecutarAsync();
await Escriptura.AfegirAutorAsync();
```

(Amb un `Main` clàssic, cal declarar-lo `static async Task Main(string[] args)`.)

### 6.4 En esdeveniments WPF (`Loaded`, `Click`…)

La signatura d'un gestor d'esdeveniments és fixa (`void`), i per això aquí, **i només aquí**, s'escriu `async void`.

> 💡 En un projecte WPF (`net10.0-windows`, `<UseWPF>true</UseWPF>`) cal afegir els mateixos paquets NuGet i la mateixa línia per copiar `appsettings.json` que al §4.2.

```xml
<!-- MainWindow.xaml -->
<Window x:Class="BibliotecaWpf.MainWindow"
        xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Biblioteca" Height="400" Width="700"
        Loaded="Window_Loaded">
    <DockPanel Margin="10">
        <StackPanel DockPanel.Dock="Top" Orientation="Horizontal" Margin="0,0,0,8">
            <TextBox x:Name="txtGenere" Width="150" />
            <Button x:Name="btnCercar" Content="Cercar per gènere" Margin="6,0" Click="BtnCercar_Click" />
            <TextBlock x:Name="txtEstat" VerticalAlignment="Center" />
        </StackPanel>
        <DataGrid x:Name="dgLlibres" IsReadOnly="True" AutoGenerateColumns="True" />
    </DockPanel>
</Window>
```

```csharp
// MainWindow.xaml.cs
using System.Windows;
using BibliotecaEF.Data;
using Microsoft.EntityFrameworkCore;

public partial class MainWindow : Window
{
    public MainWindow() => InitializeComponent();

    // Loaded: carregar les dades en obrir la finestra
    private async void Window_Loaded(object sender, RoutedEventArgs e)
    {
        try
        {
            txtEstat.Text = "Carregant...";

            await using var db = new BibliotecaContext();
            dgLlibres.ItemsSource = await db.Llibres
                .AsNoTracking()
                .OrderBy(l => l.Titol)
                .Select(l => new { l.Titol, l.Genere, l.AnyPublicacio, l.ExemplarsDisponibles })
                .ToListAsync();

            // Després de l'await tornem a ser al fil de la UI: podem tocar controls sense problema
            txtEstat.Text = $"{dgLlibres.Items.Count} llibres";
        }
        catch (Exception ex)
        {
            txtEstat.Text = "";
            MessageBox.Show($"No s'han pogut carregar els llibres:\n{ex.Message}", "Error",
                            MessageBoxButton.OK, MessageBoxImage.Error);
        }
    }

    // Click: cridar un mètode del DAO
    private async void BtnCercar_Click(object sender, RoutedEventArgs e)
    {
        btnCercar.IsEnabled = false;          // evita dobles clics (dues consultes alhora)
        try
        {
            var llibres = await LlibreDao.CercarPerGenereAsync(txtGenere.Text.Trim());
            dgLlibres.ItemsSource = llibres;
            txtEstat.Text = $"{llibres.Count} resultats";
        }
        catch (Exception ex)
        {
            MessageBox.Show(ex.Message, "Error", MessageBoxButton.OK, MessageBoxImage.Error);
        }
        finally
        {
            btnCercar.IsEnabled = true;       // es torna a activar passi el que passi
        }
    }
}
```

Tres coses a fixar-se'n:

- **`try`/`catch` sempre dins d'un `async void`.** Una excepció que surti d'un `async void` no la pot capturar ningú des de fora, i **tanca l'aplicació**.
- **Desactivar el botó mentre treballa.** Amb `await` la finestra continua responent, i l'usuari pot tornar a clicar. Desactivar el botó evita operacions duplicades.
- **El SQL que genera EF el veureu a la finestra *Sortida* de Visual Studio** (no hi ha consola en WPF), si `MostrarSql` és `true` (§5.3).
- **El codi que hi ha després de l'`await` s'executa al fil de la UI**, i per tant es poden actualitzar els controls directament. No cal `Dispatcher`.

### 6.5 I amb MVVM (CommunityToolkit.Mvvm)?

Amb comandes no cal `async void`: l'atribut `[RelayCommand]` sobre un mètode `async Task` genera una comanda asíncrona (`AsyncRelayCommand`). Per defecte, aquesta comanda **no deixa tornar-la a executar mentre la primera execució no ha acabat**: el botó vinculat es desactiva sol.

```csharp
public partial class LlibresViewModel : ObservableObject
{
    [ObservableProperty]
    private List<Llibre> llibres = [];

    [RelayCommand]                                   // genera CarregarLlibresCommand
    private async Task CarregarLlibresAsync()
    {
        Llibres = await LlibreDao.CercarPerGenereAsync("Fantasia");
    }
}
```

```xml
<Button Content="Carregar" Command="{Binding CarregarLlibresCommand}" />
```

### 6.6 Resum

| Situació | Signatura |
|---|---|
| Mètode del DAO que retorna dades | `async Task<List<Llibre>> GetAllAsync()` |
| Mètode del DAO que no retorna res | `async Task DeleteAsync(int id)` |
| Gestor d'esdeveniment WPF | `async void Button_Click(object s, RoutedEventArgs e)` + `try/catch` |
| Comanda MVVM | `[RelayCommand] async Task XxxAsync()` |
| Punt d'entrada de consola | `await` directe a `Program.cs` |
| **Mai** | `.Result`, `.Wait()`, oblidar l'`await` |

---

## 7. Operacions bàsiques (CRUD)

Per organitzar els exemples, posarem cada bloc en una classe estàtica dins d'una carpeta `Exemples/` i la cridarem des de `Program.cs`. Totes necessiten aquests `using`:

```csharp
using BibliotecaEF.Data;
using BibliotecaEF.Models;
using Microsoft.EntityFrameworkCore;   // ToListAsync, FirstOrDefaultAsync, Include...
```

> ⚠️ Si no apareixen `ToListAsync()` i companyia, és que falta `using Microsoft.EntityFrameworkCore;`. Els mètodes asíncrons són mètodes d'extensió d'aquest namespace, no de `System.Linq`.

### 7.1 SELECT: llegir dades

```csharp
// Exemples/Lectura.cs
namespace BibliotecaEF.Exemples;

public static class Lectura
{
    public static async Task ExecutarAsync()
    {
        await using var db = new BibliotecaContext();

        // 1. Tota la taula, ordenada
        List<Llibre> tots = await db.Llibres
            .OrderBy(l => l.Titol)
            .ToListAsync();

        foreach (var l in tots)
            Console.WriteLine($"{l.Id,2} {l.Titol} ({l.AnyPublicacio})");

        // 2. Per clau primària. Retorna null si no existeix.
        Llibre? llibre = await db.Llibres.FindAsync(3);
        Console.WriteLine(llibre?.Titol ?? "No trobat");

        // 3. El primer que compleixi una condició (o null)
        Soci? soci = await db.Socis.FirstOrDefaultAsync(s => s.NumCarnet == "S0002");

        // 4. Filtres combinats (WHERE ... AND ...)
        var cfAntiga = await db.Llibres
            .Where(l => l.Genere == "Ciència-ficció" && l.AnyPublicacio < 1960)
            .ToListAsync();

        // 5. LIKE: Contains / StartsWith / EndsWith
        var autorsAmbLe = await db.Autors
            .Where(a => a.Cognoms.Contains("Le"))
            .ToListAsync();

        // 6. Projecció: només algunes columnes (SELECT titol, any_publicacio ...)
        var titols = await db.Llibres
            .Select(l => new { l.Titol, l.AnyPublicacio })
            .ToListAsync();

        // 7. Existeix (EXISTS)? Quants (COUNT)? Suma (SUM)?
        bool hiHaFantasia  = await db.Llibres.AnyAsync(l => l.Genere == "Fantasia");      // true / false
        int  numFantasia   = await db.Llibres.CountAsync(l => l.Genere == "Fantasia");    // nombre de files: 3 títols
        int  disponibles   = await db.Llibres.SumAsync(l => l.ExemplarsDisponibles);      // suma d'una columna: total d'exemplars

        // 8. Paginació (LIMIT / OFFSET)
        var pagina2 = await db.Llibres.OrderBy(l => l.Id).Skip(3).Take(3).ToListAsync();
    }
}
```

**Execució diferida.** Una consulta LINQ sobre un `DbSet` és un `IQueryable`: és una *descripció* de la consulta, no les dades. **El SQL s'executa quan es materialitza** amb `ToListAsync`, `FirstOrDefaultAsync`, `CountAsync`, `foreach`… Mentrestant, la consulta es pot anar construint per parts:

```csharp
IQueryable<Llibre> consulta = db.Llibres;            // encara no s'ha executat res

if (nomesDisponibles)
    consulta = consulta.Where(l => l.ExemplarsDisponibles > 0);
if (genere is not null)
    consulta = consulta.Where(l => l.Genere == genere);

Console.WriteLine(consulta.ToQueryString());         // mostra el SQL sense executar-lo
var resultat = await consulta.ToListAsync();         // ara sí: una sola consulta SQL
```

> ⚠️ **Compte amb això:** `db.Llibres.ToList().Where(...)` primer porta **tota la taula** a memòria i després filtra en C#. En canvi, `db.Llibres.Where(...).ToList()` filtra a MySQL. L'ordre importa molt!

### 7.2 El *change tracker*: el concepte clau

Quan EF carrega una entitat, en guarda una còpia de l'estat original. En cridar `SaveChangesAsync()`, compara l'estat actual amb l'original i genera els `INSERT`/`UPDATE`/`DELETE` necessaris.

Cada entitat seguida té un **estat**:

| Estat | Significat | Què fa `SaveChanges` |
|---|---|---|
| `Detached` | EF no en sap res | Res |
| `Unchanged` | Carregada i sense canvis | Res |
| `Added` | Nova (`Add`) | `INSERT` |
| `Modified` | Alguna propietat ha canviat | `UPDATE` (només les columnes canviades) |
| `Deleted` | Marcada per esborrar (`Remove`) | `DELETE` |

```csharp
await using var db = new BibliotecaContext();

var llibre = await db.Llibres.FirstAsync(l => l.Id == 7);
Console.WriteLine(db.Entry(llibre).State);          // Unchanged

llibre.ExemplarsTotals = 3;
Console.WriteLine(db.Entry(llibre).State);          // Modified

Console.WriteLine(db.ChangeTracker.DebugView.LongView);   // detall de tot el que segueix el context
```

**`AsNoTracking()`**: per a consultes de només lectura (llistats, informes) no cal que EF segueixi els objectes. Les consultes són més ràpides i gasten menys memòria, però **els canvis que hi feu no es guardaran**:

```csharp
var llibre = await db.Llibres.AsNoTracking().FirstAsync(l => l.Id == 7);
llibre.ExemplarsTotals = 99;
await db.SaveChangesAsync();     // no fa RES: aquest objecte no està seguit
```

Aquest és l'error número 1 dels que comencen: "he fet l'update i no ha canviat res".

### 7.3 INSERT

```csharp
// Exemples/Escriptura.cs
namespace BibliotecaEF.Exemples;

public static class Escriptura
{
    public static async Task<int> AfegirAutorAsync()
    {
        await using var db = new BibliotecaContext();

        var autor = new Autor
        {
            Nom = "Maria Aurèlia",
            Cognoms = "Capmany",
            Nacionalitat = "Catalana",
            AnyNaixement = 1918
        };

        db.Autors.Add(autor);                // estat: Added
        await db.SaveChangesAsync();         // INSERT INTO `autor` ...

        // EF recupera l'AUTO_INCREMENT i l'assigna a l'objecte
        Console.WriteLine($"Nou autor amb Id = {autor.Id}");
        return autor.Id;
    }
}
```

**Inserir un objecte amb relacions.** Si afegim un llibre nou amb autors, EF insereix el llibre, recupera el seu Id i insereix les files de `llibre_autor`, tot en un sol `SaveChanges`:

```csharp
public static async Task AfegirLlibreAmbAutorsAsync()
{
    await using var db = new BibliotecaContext();

    // Autors que ja existeixen (han d'estar seguits pel context)
    var pratchett = await db.Autors.FirstAsync(a => a.Cognoms == "Pratchett");

    var llibre = new Llibre
    {
        Isbn = "978-0-0000-0010-0",
        Titol = "Guàrdies! Guàrdies!",
        AnyPublicacio = 1989,
        Genere = "Fantasia",
        ExemplarsTotals = 2,
        ExemplarsDisponibles = 2
    };
    llibre.Autors.Add(pratchett);          // relació N-M

    db.Llibres.Add(llibre);
    await db.SaveChangesAsync();           // INSERT llibre + INSERT llibre_autor
}
```

Per inserir diversos objectes alhora: `db.Autors.AddRange(a1, a2, a3);`.

### 7.4 UPDATE

**Cas habitual (connectat):** carregar, modificar i guardar amb el mateix context.

```csharp
public static async Task CanviarExemplarsAsync(int llibreId, int nousTotals)
{
    await using var db = new BibliotecaContext();

    var llibre = await db.Llibres.FindAsync(llibreId)
        ?? throw new InvalidOperationException($"No existeix el llibre {llibreId}");

    int diferencia = nousTotals - llibre.ExemplarsTotals;
    llibre.ExemplarsTotals = nousTotals;
    llibre.ExemplarsDisponibles += diferencia;

    await db.SaveChangesAsync();
    // UPDATE `llibre` SET `exemplars_disponibles` = @p0, `exemplars_totals` = @p1 WHERE `id` = @p2;
}
```

Fixeu-vos que **no hi ha cap mètode `Update()`**. Modificar la propietat és suficient, perquè el *change tracker* ho detecta.

**Cas desconnectat:** l'objecte ve d'un altre context, d'un formulari WPF o d'una API. El context nou no en sap res i cal dir-li explícitament que l'ha d'actualitzar:

```csharp
public static async Task ActualitzarDesconnectatAsync(Soci sociModificat)
{
    await using var db = new BibliotecaContext();
    db.Socis.Update(sociModificat);      // marca TOTES les propietats com a modificades
    await db.SaveChangesAsync();         // UPDATE de totes les columnes
}
```

> `Update()` també marca els objectes relacionats que porti l'entitat (el seu *graf*). Si `sociModificat.Prestecs` té elements, també es marcaran. En un DAO senzill, sovint és més clar el patró "carregar → copiar valors → guardar".

**Actualització massiva (`ExecuteUpdateAsync`, EF 7+):** executa un `UPDATE ... WHERE ...` directament, **sense carregar els objectes** i **sense passar pel change tracker**. S'executa en el moment, sense `SaveChanges`:

```csharp
int files = await db.Llibres
    .Where(l => l.Genere == "Fantasia")
    .ExecuteUpdateAsync(s => s.SetProperty(l => l.Genere, "Fantàstica"));

Console.WriteLine($"{files} llibres actualitzats");
```

### 7.5 DELETE

```csharp
public static async Task EsborrarAutorAsync(int autorId)
{
    await using var db = new BibliotecaContext();

    var autor = await db.Autors.FindAsync(autorId);
    if (autor is null) return;

    db.Autors.Remove(autor);             // estat: Deleted
    await db.SaveChangesAsync();         // DELETE FROM `autor` WHERE `id` = @p0
}
```

**Què passa si les FK ho impedeixen?** El soci 1 té préstecs i la FK és `ON DELETE RESTRICT`:

```csharp
public static async Task IntentarEsborrarSociAmbPrestecsAsync()
{
    await using var db = new BibliotecaContext();
    var soci = await db.Socis.FindAsync(1);
    db.Socis.Remove(soci!);

    try
    {
        await db.SaveChangesAsync();
    }
    catch (DbUpdateException ex)
    {
        // L'error real de MySQL és a InnerException
        Console.WriteLine($"No s'ha pogut esborrar: {ex.InnerException?.Message}");
        // Cannot delete or update a parent row: a foreign key constraint fails (...)
    }
}
```

> 💡 Bona pràctica: totes les crides a `SaveChangesAsync()` poden llençar `DbUpdateException` (violació de FK, de `UNIQUE`, de `CHECK`…). Mostreu sempre `InnerException.Message` per veure el missatge de MySQL.

**Esborrat massiu (`ExecuteDeleteAsync`):**

```csharp
int esborrats = await db.Prestecs
    .Where(p => p.DataRetorn != null && p.DataPrestec < new DateTime(2026, 1, 1))
    .ExecuteDeleteAsync();
```

### 7.6 Resum CRUD

| Operació | Codi | SQL |
|---|---|---|
| Llegir | `await db.X.Where(...).ToListAsync()` | `SELECT` |
| Inserir | `db.X.Add(obj); await db.SaveChangesAsync();` | `INSERT` |
| Modificar | `obj.Prop = valor; await db.SaveChangesAsync();` | `UPDATE` |
| Esborrar | `db.X.Remove(obj); await db.SaveChangesAsync();` | `DELETE` |
| Modificar en bloc | `await db.X.Where(...).ExecuteUpdateAsync(...)` | `UPDATE ... WHERE` |
| Esborrar en bloc | `await db.X.Where(...).ExecuteDeleteAsync()` | `DELETE ... WHERE` |

---

## 8. Consultes amb relacions (joins) i condicions

### 8.1 Les relacions NO es carreguen soles

```csharp
await using var db = new BibliotecaContext();
var llibre = await db.Llibres.FirstAsync(l => l.Id == 8);   // Bons auguris

Console.WriteLine(llibre.Autors.Count);    // 0 !!!
```

Té dos autors, però surt **0**. EF només ha fet `SELECT ... FROM llibre`. Com que el codi generat inicialitza la col·lecció amb `new List<Autor>()`, no hi ha cap error: simplement està **buida**. Això enganya molt. EF Core **no carrega les relacions si no li ho demanem**.

Hi ha tres maneres de demanar-li-ho:

| Estratègia | Com | Quan |
|---|---|---|
| **Eager loading** | `Include(...)` | Sé d'entrada que necessitaré les relacions |
| **Projecció** | `Select(x => new { x.Llibre.Titol, ... })` | Només vull algunes dades (la més eficient) |
| **Càrrega explícita** | `db.Entry(x).Collection(...).LoadAsync()` | Casos puntuals |

*(També existeix el* lazy loading *automàtic, però no l'activarem: amaga consultes i provoca fàcilment el problema N+1.)*

### 8.2 `Include` i `ThenInclude`

```csharp
// Exemples/Relacions.cs
namespace BibliotecaEF.Exemples;

public static class Relacions
{
    // Llibres amb els seus autors (N-M)
    public static async Task LlibresAmbAutorsAsync()
    {
        await using var db = new BibliotecaContext();

        var llibres = await db.Llibres
            .AsNoTracking()
            .Include(l => l.Autors)
            .OrderBy(l => l.Titol)
            .ToListAsync();

        foreach (var l in llibres)
        {
            string autors = string.Join(", ", l.Autors.Select(a => $"{a.Nom} {a.Cognoms}"));
            Console.WriteLine($"{l.Titol} — {autors}");
        }
    }

    // Socis → préstecs → llibre (dos nivells)
    public static async Task SocisAmbPrestecsAsync()
    {
        await using var db = new BibliotecaContext();

        var socis = await db.Socis
            .AsNoTracking()
            .Include(s => s.Prestecs)
                .ThenInclude(p => p.Llibre)
            .ToListAsync();

        foreach (var s in socis)
        {
            Console.WriteLine($"{s.Nom} {s.Cognoms} ({s.Prestecs.Count} préstecs)");
            foreach (var p in s.Prestecs)
                Console.WriteLine($"   - {p.Llibre.Titol} {(p.DataRetorn is null ? "[ACTIU]" : "")}");
        }
    }

    // Include filtrat: només els préstecs actius
    public static async Task SocisAmbPrestecsActiusAsync()
    {
        await using var db = new BibliotecaContext();

        var socis = await db.Socis
            .AsNoTracking()
            .Include(s => s.Prestecs.Where(p => p.DataRetorn == null))
                .ThenInclude(p => p.Llibre)
            .ToListAsync();
        // ...
    }
}
```

**El problema N+1.** Això funciona, però fa **1 consulta per als llibres + 1 per cada llibre**:

```csharp
var llibres = await db.Llibres.ToListAsync();                    // 1 consulta
foreach (var l in llibres)
    await db.Entry(l).Collection(x => x.Autors).LoadAsync();     // + N consultes
```

Amb 9 llibres no es nota; amb 10.000 sí. Activeu `MostrarSql` i compareu-ho amb la versió amb `Include`, que fa **una sola** consulta.

> 💡 Si un `Include` porta moltes col·leccions, el `JOIN` resultant pot multiplicar les files (*explosió cartesiana*). `AsSplitQuery()` fa que EF ho separi en diverses consultes. És un tema per a més endavant.

### 8.3 Projeccions a través de les navegacions

Quan no necessitem les entitats senceres, la millor opció és **projectar**. EF genera els `JOIN` necessaris sense cap `Include`:

```csharp
// Préstecs vençuts: actius i amb la data límit passada
public static async Task PrestecsVencutsAsync()
{
    await using var db = new BibliotecaContext();
    DateTime avui = DateTime.Today;

    var vencuts = await db.Prestecs
        .Where(p => p.DataRetorn == null && p.DataLimit < avui)
        .OrderBy(p => p.DataLimit)
        .Select(p => new
        {
            Soci  = p.Soci.Nom + " " + p.Soci.Cognoms,   // JOIN soci
            p.Soci.Email,
            Llibre = p.Llibre.Titol,                     // JOIN llibre
            p.DataLimit
        })
        .ToListAsync();

    foreach (var v in vencuts)
    {
        int dies = (avui - v.DataLimit.Date).Days;        // càlcul en C#, ja amb les dades a memòria
        Console.WriteLine($"{v.Soci} té '{v.Llibre}' amb {dies} dies de retard ({v.Email ?? "sense email"})");
    }
}
```

SQL generat (aproximat):

```sql
SELECT CONCAT(`s`.`nom`, ' ', `s`.`cognoms`) AS `Soci`, `s`.`email`, `l`.`titol` AS `Llibre`, `p`.`data_limit`
FROM `prestec` AS `p`
INNER JOIN `soci`   AS `s` ON `p`.`soci_id`   = `s`.`id`
INNER JOIN `llibre` AS `l` ON `p`.`llibre_id` = `l`.`id`
WHERE `p`.`data_retorn` IS NULL AND `p`.`data_limit` < @avui
ORDER BY `p`.`data_limit`
```

> Els objectes anònims (`new { ... }`) no estan seguits pel change tracker, i per tant no cal `AsNoTracking()`.

### 8.4 Condicions sobre relacions: `Any`, `All`, `Count`

```csharp
// Llibres d'algun autor català           → EXISTS (subconsulta)
var catalans = await db.Llibres
    .Where(l => l.Autors.Any(a => a.Nacionalitat == "Catalana"))
    .Select(l => l.Titol)
    .ToListAsync();

// Autors sense cap llibre               → NOT EXISTS
var senseLlibres = await db.Autors
    .Where(a => !a.Llibres.Any())
    .ToListAsync();                                  // Montserrat Roig

// Socis amb més d'un préstec actiu
var socisActius = await db.Socis
    .Where(s => s.Prestecs.Count(p => p.DataRetorn == null) > 1)
    .ToListAsync();

// Llibres amb més d'un autor
var coautoria = await db.Llibres
    .Where(l => l.Autors.Count > 1)
    .Select(l => l.Titol)
    .ToListAsync();                                  // Bons auguris
```

### 8.5 `join` explícit

Les navegacions cobreixen el 90 % dels casos. El `join` explícit és útil quan **no hi ha navegació** (per exemple, per relacionar per una columna que no és FK) o quan es vol el control total:

```csharp
// Sintaxi de consulta (s'assembla al SQL)
var actius =
    from p in db.Prestecs
    join s in db.Socis   on p.SociId   equals s.Id
    join l in db.Llibres on p.LlibreId equals l.Id
    where p.DataRetorn == null
    orderby s.Cognoms
    select new { s.Nom, s.Cognoms, l.Titol, p.DataLimit };

var llista = await actius.ToListAsync();
```

```csharp
// La mateixa consulta amb sintaxi de mètodes
var llista2 = await db.Prestecs
    .Where(p => p.DataRetorn == null)
    .Join(db.Socis, p => p.SociId, s => s.Id, (p, s) => new { p, s })
    .Join(db.Llibres, ps => ps.p.LlibreId, l => l.Id,
          (ps, l) => new { ps.s.Nom, ps.s.Cognoms, l.Titol, ps.p.DataLimit })
    .OrderBy(x => x.Cognoms)
    .ToListAsync();
```

Comparant les dues versions es veu per què la sintaxi de consulta és més llegible per als joins.

### 8.6 LEFT JOIN

Volem **tots** els socis, i el títol del préstec actiu si en tenen. Amb EF Core 9 el *left join* s'escriu amb `join ... into` + `DefaultIfEmpty()`:

```csharp
var socisIPrestecs =
    from s in db.Socis
    join p in db.Prestecs.Where(p => p.DataRetorn == null)
        on s.Id equals p.SociId into prestecsDelSoci
    from p in prestecsDelSoci.DefaultIfEmpty()          // ← converteix-ho en LEFT JOIN
    orderby s.Cognoms
    select new
    {
        Soci = s.Nom + " " + s.Cognoms,
        Llibre = p == null ? "(cap préstec actiu)" : p.Llibre.Titol
    };

foreach (var x in await socisIPrestecs.ToListAsync())
    Console.WriteLine($"{x.Soci}: {x.Llibre}");          // en Pau Mas surt amb "(cap préstec actiu)"
```

> 💡 A **EF Core 10** (.NET 10) hi ha els operadors `LeftJoin` i `RightJoin`, molt més llegibles. És un dels motius per passar a EF 10 quan Pomelo el suporti.

### 8.7 Agrupacions i agregats (`GroupBy`)

```csharp
// Nombre de títols i d'exemplars per gènere
var perGenere = await db.Llibres
    .GroupBy(l => l.Genere)
    .Select(g => new
    {
        Genere     = g.Key,
        Titols     = g.Count(),
        Exemplars  = g.Sum(l => l.ExemplarsTotals),
        Disponibles = g.Sum(l => l.ExemplarsDisponibles)
    })
    .OrderByDescending(x => x.Titols)
    .ToListAsync();

// Rànquing de socis per nombre de préstecs (inclou els que en tenen 0)
var ranquing = await db.Socis
    .Select(s => new { s.Nom, s.Cognoms, Total = s.Prestecs.Count() })
    .OrderByDescending(x => x.Total)
    .ToListAsync();

// Autors amb el nombre de llibres que tenen al catàleg
var autorsILlibres = await db.Autors
    .Select(a => new { Autor = a.Nom + " " + a.Cognoms, NumLlibres = a.Llibres.Count })
    .OrderByDescending(x => x.NumLlibres)
    .ToListAsync();
```

> ⚠️ Dins d'un `GroupBy` traduït a SQL, al `Select` només hi poden anar la clau (`g.Key`) i agregats (`Count`, `Sum`, `Max`…). Si demaneu `g.ToList()` o objectes sencers, EF no sabrà traduir-ho i llençarà una excepció *"could not be translated"*.

### 8.8 Què es pot traduir a SQL i què no

EF ha de convertir l'expressió a SQL. Si feu servir un mètode propi dins d'un `Where`, no podrà:

```csharp
bool EsAntic(Llibre l) => l.AnyPublicacio < 1960;

var x = await db.Llibres.Where(l => EsAntic(l)).ToListAsync();   // ❌ InvalidOperationException: could not be translated
```

Solucions: escriure la condició directament dins de la lambda, o (si les dades són poques) portar-les primer a memòria amb `ToListAsync()` i filtrar després en C#, sabent el que això costa.

---

## 9. Transaccions i concurrència

### 9.1 Idea clau: un `SaveChanges` ja és una transacció

**Tots els canvis pendents que s'envien en una mateixa crida a `SaveChangesAsync()` s'executen dins d'una única transacció.** O s'apliquen tots, o no se n'aplica cap.

Exemple: fer un préstec implica **inserir** a `prestec` i **decrementar** `exemplars_disponibles` a `llibre`:

```csharp
// Exemples/Transaccions.cs
namespace BibliotecaEF.Exemples;

public static class Transaccions
{
    public static async Task<int> FerPrestecAsync(int llibreId, int sociId, int dies = 21)
    {
        await using var db = new BibliotecaContext();

        var llibre = await db.Llibres.FindAsync(llibreId)
            ?? throw new InvalidOperationException($"No existeix el llibre {llibreId}");

        if (llibre.ExemplarsDisponibles <= 0)
            throw new InvalidOperationException($"No queden exemplars de '{llibre.Titol}'");

        llibre.ExemplarsDisponibles--;                       // UPDATE pendent

        var prestec = new Prestec
        {
            Llibre = llibre,                                  // o LlibreId = llibreId
            SociId = sociId,
            DataPrestec = DateTime.Now,
            DataLimit = DateTime.Today.AddDays(dies).AddDays(1).AddSeconds(-1)
        };
        db.Prestecs.Add(prestec);                             // INSERT pendent

        await db.SaveChangesAsync();                          // BEGIN; UPDATE...; INSERT...; COMMIT;
        return prestec.Id;
    }
}
```

Amb `MostrarSql` activat es veu el `BEGIN`/`COMMIT` (o *"Beginning transaction"* / *"Committing transaction"*) al registre. Si l'`INSERT` fallés (per exemple, si el soci no existeix), l'`UPDATE` també es desfaria.

**Conclusió:** abans de posar una transacció explícita, pregunteu-vos si podeu fer-ho tot amb un sol `SaveChanges`. Moltes vegades sí.

### 9.2 Quan cal una transacció explícita

Cal quan l'operació **no cap en un sol `SaveChanges`**:

- hi ha **diversos `SaveChangesAsync()`** que han d'anar junts;
- es barreja `SaveChanges` amb **`ExecuteUpdateAsync` / `ExecuteDeleteAsync`**, que s'executen immediatament i cadascun per separat;
- es barreja EF amb **SQL directe** (`db.Database.ExecuteSqlAsync(...)`).

**Exemple: donar de baixa un soci.** Volem (1) tancar tots els seus préstecs actius i retornar els exemplars, i (2) anonimitzar les seves dades personals. Si el pas 2 falla després d'haver fet el pas 1, la BD quedaria inconsistent.

```csharp
public static async Task DonarDeBaixaSociAsync(int sociId, bool simularError = false)
{
    await using var db = new BibliotecaContext();
    await using var tx = await db.Database.BeginTransactionAsync();

    try
    {
        // Pas 1: tancar préstecs actius i retornar exemplars (change tracker + SaveChanges)
        var actius = await db.Prestecs
            .Include(p => p.Llibre)
            .Where(p => p.SociId == sociId && p.DataRetorn == null)
            .ToListAsync();

        foreach (var p in actius)
        {
            p.DataRetorn = DateTime.Now;
            p.Llibre.ExemplarsDisponibles++;
        }
        await db.SaveChangesAsync();                // s'executa DINS de tx (encara sense commit)

        if (simularError)
            throw new InvalidOperationException("Error simulat entre el pas 1 i el pas 2");

        // Pas 2: anonimitzar el soci (ExecuteUpdate: s'executa al moment, també dins de tx)
        int files = await db.Socis
            .Where(s => s.Id == sociId)
            .ExecuteUpdateAsync(s => s
                .SetProperty(x => x.Nom, "Anònim")
                .SetProperty(x => x.Cognoms, "")
                .SetProperty(x => x.Email, (string?)null)
                .SetProperty(x => x.NumCarnet, x => "BAIXA" + x.Id.ToString()));

        if (files == 0)
            throw new InvalidOperationException($"No existeix el soci {sociId}");

        await tx.CommitAsync();                     // ara sí: tot queda guardat
        Console.WriteLine($"Soci {sociId} donat de baixa ({actius.Count} préstecs tancats).");
    }
    catch
    {
        await tx.RollbackAsync();                   // es desfà TOT, també el pas 1
        throw;
    }
}
```

Proveu-ho:

```csharp
try { await Transaccions.DonarDeBaixaSociAsync(1, simularError: true); }
catch (Exception ex) { Console.WriteLine(ex.Message); }
// Comproveu a MySQL que el préstec 2 continua actiu i que 'Un mag de Terramar' té 1 exemplar disponible.

await Transaccions.DonarDeBaixaSociAsync(1);
// Ara sí: préstec tancat, exemplar retornat i soci anonimitzat.
```

> 💡 Si el `tx` es destrueix (`await using`) sense `CommitAsync()`, EF fa *rollback* automàticament. El `RollbackAsync()` explícit és redundant, però deixa clara la intenció, i a classe és millor que es vegi.

**Nivell d'aïllament.** Per defecte, MySQL/InnoDB fa servir `REPEATABLE READ`. Si cal, es pot indicar un altre nivell:

```csharp
await using var tx = await db.Database.BeginTransactionAsync(System.Data.IsolationLevel.Serializable);
```

### 9.3 Concurrència optimista: dos usuaris alhora

L'exemple de §9.1 té un problema que una transacció **no** soluciona. Suposem que queda **1** exemplar i dos bibliotecaris fan el préstec alhora:

```
Bibliotecari A: llegeix disponibles = 1
Bibliotecari B: llegeix disponibles = 1
A: UPDATE ... SET disponibles = 0   ✔
B: UPDATE ... SET disponibles = 0   ✔   ← el CHECK no salta (0 és vàlid), però hem deixat 2 llibres!
```

És una **actualització perduda** (*lost update*). La solució habitual a EF és la **concurrència optimista**: marquem la columna com a *concurrency token*, i EF afegeix el valor original al `WHERE` de l'`UPDATE`:

```sql
UPDATE llibre SET exemplars_disponibles = 0
WHERE id = 5 AND exemplars_disponibles = 1;   -- si algú ja l'ha canviat, afecta 0 files
```

Si l'`UPDATE` afecta 0 files, EF llença `DbUpdateConcurrencyException`. La configuració es fa al fitxer parcial, aprofitant `OnModelCreatingPartial`:

```csharp
// Data/BibliotecaContext.Model.cs   ← fitxer NOU, escrit per nosaltres
using BibliotecaEF.Models;
using Microsoft.EntityFrameworkCore;

namespace BibliotecaEF.Data;

public partial class BibliotecaContext
{
    partial void OnModelCreatingPartial(ModelBuilder modelBuilder)
    {
        modelBuilder.Entity<Llibre>()
            .Property(l => l.ExemplarsDisponibles)
            .IsConcurrencyToken();
    }
}
```

Simulació amb dos contextos:

```csharp
public static async Task SimularConcurrenciaAsync()
{
    await using var dbA = new BibliotecaContext();
    await using var dbB = new BibliotecaContext();

    var llibreA = await dbA.Llibres.FindAsync(5);   // Els desposseïts: 1 disponible
    var llibreB = await dbB.Llibres.FindAsync(5);

    llibreA!.ExemplarsDisponibles--;
    await dbA.SaveChangesAsync();                   // ✔

    llibreB!.ExemplarsDisponibles--;
    try
    {
        await dbB.SaveChangesAsync();               // ✘ 0 files afectades
    }
    catch (DbUpdateConcurrencyException)
    {
        Console.WriteLine("Un altre usuari ha modificat aquest llibre. Torneu-ho a provar.");
    }
}
```

> Una alternativa més general és afegir a la taula una columna de versió (`TIMESTAMP` / `rowversion`) i marcar-la amb `IsRowVersion()`. Així qualsevol canvi a la fila es detecta, no només el d'una columna concreta.

**Recordatori:** després de provar els exemples d'aquesta secció, torneu a executar `biblioteca.sql` per deixar les dades com al principi.

---

## 10. Code First: generar la BD a partir del codi

A **Code First** fem el camí invers: **escrivim les classes C#** i EF genera (i fa evolucionar) l'esquema de la BD mitjançant **migracions**.

Farem un **projecte nou**, perquè no es barregi amb l'anterior:

```bash
dotnet new console -n BibliotecaCF -f net10.0
cd BibliotecaCF
```

Feu servir el mateix `.csproj` (paquets) i el mateix `appsettings.json` del §4. Ara farem servir la cadena `BibliotecaCF`, que apunta a la BD `biblioteca_cf`. **Aquesta BD no existeix: la crearà EF.**

### 10.1 Les entitats

EF dedueix moltes coses per **convenció**:

- una propietat anomenada `Id` (o `<Classe>Id`) és la clau primària; si és `int`, serà `AUTO_INCREMENT`;
- una propietat `XxxId` acompanyada d'una navegació `Xxx` és una FK;
- `string?` → columna `NULL`; `string` (amb `Nullable` activat) → `NOT NULL`;
- dues col·leccions que s'apunten mútuament (`List<Llibre>` ↔ `List<Autor>`) → relació N-M amb una taula d'unió automàtica.

```csharp
// Models/Autor.cs
namespace BibliotecaCF.Models;

public class Autor
{
    public int Id { get; set; }
    public required string Nom { get; set; }
    public required string Cognoms { get; set; }
    public string? Nacionalitat { get; set; }
    public int? AnyNaixement { get; set; }

    public List<Llibre> Llibres { get; set; } = [];
}
```

```csharp
// Models/Llibre.cs
namespace BibliotecaCF.Models;

public class Llibre
{
    public int Id { get; set; }
    public required string Isbn { get; set; }
    public required string Titol { get; set; }
    public int? AnyPublicacio { get; set; }
    public required string Genere { get; set; }
    public int ExemplarsTotals { get; set; }
    public int ExemplarsDisponibles { get; set; }

    public List<Autor> Autors { get; set; } = [];
    public List<Prestec> Prestecs { get; set; } = [];
}
```

```csharp
// Models/Soci.cs
namespace BibliotecaCF.Models;

public class Soci
{
    public int Id { get; set; }
    public required string NumCarnet { get; set; }
    public required string Nom { get; set; }
    public required string Cognoms { get; set; }
    public string? Email { get; set; }
    public DateTime DataAlta { get; set; }

    public List<Prestec> Prestecs { get; set; } = [];
}
```

```csharp
// Models/Prestec.cs
namespace BibliotecaCF.Models;

public class Prestec
{
    public int Id { get; set; }

    public int LlibreId { get; set; }
    public Llibre Llibre { get; set; } = null!;

    public int SociId { get; set; }
    public Soci Soci { get; set; } = null!;

    public DateTime DataPrestec { get; set; }
    public DateTime DataLimit { get; set; }
    public DateTime? DataRetorn { get; set; }
}
```

Fixeu-vos que són classes **POCO** (*Plain Old CLR Objects*): no hereten de res ni depenen d'EF.

### 10.2 El `DbContext` i la configuració (Fluent API)

El que EF no pot deduir per convenció ho indiquem a `OnModelCreating`:

```csharp
// Data/BibliotecaCFContext.cs
using BibliotecaCF.Models;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;

namespace BibliotecaCF.Data;

public class BibliotecaCFContext : DbContext
{
    public DbSet<Autor> Autors => Set<Autor>();
    public DbSet<Llibre> Llibres => Set<Llibre>();
    public DbSet<Soci> Socis => Set<Soci>();
    public DbSet<Prestec> Prestecs => Set<Prestec>();

    private static readonly Lazy<IConfiguration> Config = new(() =>
        new ConfigurationBuilder()
            .SetBasePath(AppContext.BaseDirectory)
            .AddJsonFile("appsettings.json", optional: false)
            .Build());

    protected override void OnConfiguring(DbContextOptionsBuilder optionsBuilder)
    {
        if (optionsBuilder.IsConfigured) return;

        string cadena = Config.Value.GetConnectionString("BibliotecaCF")
            ?? throw new InvalidOperationException("Falta la cadena 'BibliotecaCF'");

        optionsBuilder.UseMySql(cadena, new MySqlServerVersion(new Version(8, 0, 40)));
    }

    protected override void OnModelCreating(ModelBuilder modelBuilder)
    {
        modelBuilder.HasCharSet("utf8mb4");

        modelBuilder.Entity<Autor>(e =>
        {
            e.Property(a => a.Nom).HasMaxLength(100);
            e.Property(a => a.Cognoms).HasMaxLength(150);
            e.Property(a => a.Nacionalitat).HasMaxLength(50);
        });

        modelBuilder.Entity<Llibre>(e =>
        {
            e.Property(l => l.Isbn).HasMaxLength(17);
            e.HasIndex(l => l.Isbn).IsUnique();
            e.Property(l => l.Titol).HasMaxLength(200);
            e.Property(l => l.Genere).HasMaxLength(50);
            e.ToTable(t => t.HasCheckConstraint(
                "CK_Llibre_Exemplars",
                "`ExemplarsDisponibles` BETWEEN 0 AND `ExemplarsTotals`"));
        });

        modelBuilder.Entity<Soci>(e =>
        {
            e.Property(s => s.NumCarnet).HasMaxLength(10);
            e.HasIndex(s => s.NumCarnet).IsUnique();
            e.Property(s => s.Nom).HasMaxLength(100);
            e.Property(s => s.Cognoms).HasMaxLength(150);
            e.Property(s => s.Email).HasMaxLength(150);
        });

        modelBuilder.Entity<Prestec>(e =>
        {
            // Per convenció, una FK obligatòria esborra en cascada.
            // Nosaltres NO volem perdre l'historial: Restrict.
            e.HasOne(p => p.Llibre).WithMany(l => l.Prestecs)
             .HasForeignKey(p => p.LlibreId).OnDelete(DeleteBehavior.Restrict);

            e.HasOne(p => p.Soci).WithMany(s => s.Prestecs)
             .HasForeignKey(p => p.SociId).OnDelete(DeleteBehavior.Restrict);
        });

        // Dades inicials (seed): s'insereixen amb les migracions
        modelBuilder.Entity<Autor>().HasData(
            new Autor { Id = 1, Nom = "Mercè", Cognoms = "Rodoreda", Nacionalitat = "Catalana", AnyNaixement = 1908 },
            new Autor { Id = 2, Nom = "Jaume", Cognoms = "Cabré",    Nacionalitat = "Catalana", AnyNaixement = 1947 });
    }
}
```

> ⚠️ **Per què tants `HasMaxLength`?** Si no s'indica, un `string` es crea com a `longtext` a MySQL, i **MySQL no permet índexs `UNIQUE` sobre `longtext`**. La migració fallaria en crear l'índex de l'ISBN.

**Alternativa: Data Annotations.** La mateixa configuració es pot fer amb atributs sobre les propietats:

```csharp
using System.ComponentModel.DataAnnotations;
using Microsoft.EntityFrameworkCore;

[Index(nameof(NumCarnet), IsUnique = true)]
public class Soci
{
    public int Id { get; set; }

    [MaxLength(10)]
    public required string NumCarnet { get; set; }

    [MaxLength(100)]
    public required string Nom { get; set; }
    // ...
}
```

| | Data Annotations | Fluent API |
|---|---|---|
| On | A l'entitat | Al `DbContext` |
| Llegibilitat | Tot junt, molt visual | Separat del model |
| Potència | Només els casos comuns | Tot (`OnDelete`, `CHECK`, claus compostes…) |
| Entitats "netes" | No (depenen d'atributs) | Sí (POCO pures) |

Es poden combinar. Recomanació: *annotations* per a les validacions simples i Fluent API per a les relacions i la resta.

### 10.3 Primera migració

Una **migració** és una classe C# que descriu com passar l'esquema d'una versió a la següent. EF la genera comparant el model actual amb l'última migració.

```bash
dotnet ef migrations add Inicial
```

Es crea la carpeta `Migrations/`:

```
Migrations/
├── 20261202153000_Inicial.cs                  ← Up() / Down()
├── 20261202153000_Inicial.Designer.cs
└── BibliotecaCFContextModelSnapshot.cs        ← "foto" del model actual
```

```csharp
public partial class Inicial : Migration
{
    protected override void Up(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.CreateTable(
            name: "Autors",
            columns: table => new
            {
                Id = table.Column<int>(nullable: false)
                    .Annotation("MySql:ValueGenerationStrategy", MySqlValueGenerationStrategy.IdentityColumn),
                Nom = table.Column<string>(maxLength: 100, nullable: false),
                // ...
            },
            constraints: table => table.PrimaryKey("PK_Autors", x => x.Id));
        // ... resta de taules, índexs, FK i InsertData del seed
    }

    protected override void Down(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.DropTable(name: "Prestecs");
        // ...
    }
}
```

**Llegiu sempre la migració abans d'aplicar-la.** És codi generat i pot no fer exactament el que esperàveu.

Per aplicar-la a la BD:

```bash
dotnet ef database update
```

EF crea la BD `biblioteca_cf`, les taules i una taula especial, **`__EFMigrationsHistory`**, on apunta quines migracions ja s'han aplicat. Mireu-la amb Workbench.

Observeu també els noms: les taules es diuen com els `DbSet` (`Autors`, `Llibres`) i les columnes com les propietats (`ExemplarsDisponibles`). La taula d'unió N-M s'anomena `AutorLlibre`. Si voleu noms concrets: `e.ToTable("llibre")`, `e.Property(...).HasColumnName("titol")`, o el paquet `EFCore.NamingConventions` (`.UseSnakeCaseNamingConvention()`).

### 10.4 Fer evolucionar el model

Volem afegir una sinopsi opcional als llibres:

```csharp
public class Llibre
{
    // ...
    public string? Sinopsi { get; set; }
}
```

```bash
dotnet ef migrations add AfegirSinopsi
dotnet ef database update
```

La nova migració només conté el canvi:

```csharp
protected override void Up(MigrationBuilder migrationBuilder)
{
    migrationBuilder.AddColumn<string>(name: "Sinopsi", table: "Llibres", type: "longtext", nullable: true);
}

protected override void Down(MigrationBuilder migrationBuilder)
{
    migrationBuilder.DropColumn(name: "Sinopsi", table: "Llibres");
}
```

### 10.5 Ordres útils de migracions

| Ordre | Què fa |
|---|---|
| `dotnet ef migrations add <Nom>` | Crea una migració amb els canvis pendents del model |
| `dotnet ef migrations list` | Llista les migracions i quines estan aplicades |
| `dotnet ef migrations remove` | Esborra l'**última** migració (si no s'ha aplicat) |
| `dotnet ef database update` | Aplica totes les migracions pendents |
| `dotnet ef database update <Nom>` | Va (endavant o enrere) fins a aquesta migració. `0` = ho desfà tot |
| `dotnet ef migrations script -o script.sql` | Genera el SQL de les migracions (per a un DBA o per a producció) |
| `dotnet ef migrations script --idempotent` | SQL que es pot executar sobre una BD en qualsevol estat |
| `dotnet ef database drop` | Esborra la BD (demana confirmació) |

> 💡 També es poden aplicar des del codi en arrencar, amb `await db.Database.MigrateAsync();`. En desenvolupament és còmode. En producció no es recomana: és millor generar el script i revisar-lo.

### 10.6 Comprovar que tot funciona

**El codi de les consultes i del CRUD és exactament el mateix** que a Database First:

```csharp
// Program.cs (BibliotecaCF)
using BibliotecaCF.Data;
using BibliotecaCF.Models;
using Microsoft.EntityFrameworkCore;

await using var db = new BibliotecaCFContext();

var rodoreda = await db.Autors.FirstAsync(a => a.Cognoms == "Rodoreda");   // ve del seed

db.Llibres.Add(new Llibre
{
    Isbn = "978-0-0000-0001-1",
    Titol = "La plaça del Diamant",
    AnyPublicacio = 1962,
    Genere = "Novel·la",
    ExemplarsTotals = 3,
    ExemplarsDisponibles = 3,
    Autors = { rodoreda }
});
await db.SaveChangesAsync();

var llibres = await db.Llibres.Include(l => l.Autors).AsNoTracking().ToListAsync();
foreach (var l in llibres)
    Console.WriteLine($"{l.Titol} — {string.Join(", ", l.Autors.Select(a => a.Cognoms))}");
```

---

## 11. Database First vs Code First

| | **Database First** | **Code First** |
|---|---|---|
| Font de la veritat | La BD | El codi C# |
| Canvis d'esquema | Es fan a la BD (SQL) i es torna a fer scaffold | Es fan a les classes i es crea una migració |
| Historial de canvis | Fora d'EF (scripts SQL propis) | Migracions versionades amb Git |
| Control del SQL | Total (el DBA dissenya) | EF el genera (revisable amb `migrations script`) |
| Funcionalitats específiques del SGBD (triggers, vistes, procediments) | Naturals | Cal afegir-les a mà a les migracions (`migrationBuilder.Sql(...)`) |
| Quan triar-lo | BD existent, BD compartida amb altres aplicacions, DBA a l'equip | Projecte nou on l'aplicació "és propietària" de la BD |
| Risc típic | Editar els fitxers generats i perdre-ho tot amb el següent scaffold | Aplicar migracions sense revisar-les (pèrdua de dades en reanomenar columnes) |

**No són excloents.** És habitual començar amb Database First sobre una BD existent i, a partir d'aquell moment, passar a gestionar-la amb migracions (Code First). El que **no** s'ha de fer és barrejar les dues coses alhora sobre el mateix model: fer canvis a mà a la BD *i també* migracions.

---

## 12. Errors típics

| Símptoma | Causa probable | Solució |
|---|---|---|
| `NU1107` / `NU1608` en restaurar | Barreja de paquets EF Core 9 i 10 | Totes les `Microsoft.EntityFrameworkCore.*` a 9.0.x |
| Avís *"The Entity Framework tools version ... is older/newer than that of the runtime"* | Versió de `dotnet-ef` diferent de la del projecte | `dotnet tool update -g dotnet-ef --version "9.0.*"` |
| `Your startup project doesn't reference Microsoft.EntityFrameworkCore.Design` | Falta el paquet `Design` | Afegir-lo (§4.2) |
| `ToListAsync` no existeix | Falta `using Microsoft.EntityFrameworkCore;` | Afegir el `using` |
| `Access denied for user ...` | Usuari/contrasenya o permisos | Revisar `appsettings.json` i el `GRANT` |
| `Retrieval of the RSA public key is not enabled` | MySQL 8 amb `caching_sha2_password` sense SSL | Afegir `AllowPublicKeyRetrieval=True;` a la cadena (només en local) |
| `Could not find file ... appsettings.json` | No es copia a `bin/` | `<None Update="appsettings.json" CopyToOutputDirectory="PreserveNewest" />` |
| L'update "no fa res" | Entitat carregada amb `AsNoTracking()` o d'un altre context | Carregar-la amb tracking o fer `Update()` |
| Una col·lecció de navegació surt buida | Falta `Include` | §8.1 |
| `... could not be translated` | Mètode C# dins d'una consulta | §8.8 |
| `A second operation was started on this context` | Dues operacions alhora sobre el mateix context (falta un `await`) | Fer `await` de cada crida; un context per operació |
| L'aplicació WPF es penja (no respon mai més) | `.Result` o `.Wait()` sobre una tasca | `await` (§6.2) |
| L'aplicació WPF es tanca de cop en un clic | Excepció no capturada dins d'un `async void` | `try`/`catch` dins del gestor (§6.4) |
| `DbUpdateException` | Violació de FK, `UNIQUE` o `CHECK` | Llegir `ex.InnerException.Message` |
| `BLOB/TEXT column used in key specification without a key length` | Índex sobre `string` sense `HasMaxLength` (Code First) | `HasMaxLength(...)` o `[MaxLength]` |
| Canvis perduts després de tornar a fer scaffold | S'han editat els fitxers generats | Fer servir classes `partial` en fitxers a part |

---

## 13. Exercicis proposats

**Database First**

1. Llisteu tots els llibres disponibles (`ExemplarsDisponibles > 0`) d'un gènere passat per paràmetre, ordenats per any.
2. Feu un mètode `RetornarPrestecAsync(int prestecId)` que marqui la data de retorn i incrementi els exemplars disponibles. Ha de llençar una excepció si el préstec ja estava retornat. Cal una transacció explícita? Per què?
3. Mostreu, per a cada autor, el nombre total de vegades que s'han prestat els seus llibres (incloent-hi els autors amb 0).
4. Llisteu els socis que **mai** han tingut cap préstec, primer amb `!Any()` i després amb un *left join*. Compareu el SQL generat (`ToQueryString()`).
5. Feu un mètode `RenovarPrestecAsync(int prestecId)` que allargui 14 dies la data límit, només si el préstec no està vençut.
6. Afegiu a la BD (amb SQL) una taula `editorial` relacionada 1-N amb `llibre`. Torneu a fer scaffold amb `--force` i comproveu que els fitxers `partial` propis no s'han perdut.

**Transaccions**

7. Feu un "préstec múltiple": un soci s'endu 3 llibres. Si algun no té exemplars, no s'ha de fer cap dels tres préstecs. Feu-ho primer amb un sol `SaveChanges` i després penseu si hi ha algun cas que necessiti una transacció explícita.
8. Feu dues finestres de consola executant `FerPrestecAsync` sobre el mateix llibre (amb un `Console.ReadLine()` entre la lectura i el `SaveChanges`). Observeu què passa amb i sense el *concurrency token*.

**Code First**

9. Afegiu a `BibliotecaCF` una entitat `Sancio` (soci, data, import, motiu) i la migració corresponent. Reviseu el codi de la migració abans d'aplicar-la.
10. Renombreu la propietat `Sinopsi` a `Resum` i creeu-ne la migració. EF ha generat un `RenameColumn` o un `DropColumn` + `AddColumn`? Quin risc té el segon cas?

**Integració (enllaç amb WPF)**

11. Moveu els mètodes de §7 a una classe `LlibreDao` amb mètodes asíncrons (`GetAllAsync`, `GetByIdAsync`, `InsertAsync`, `UpdateAsync`, `DeleteAsync`), on cada mètode crea el seu `BibliotecaContext`. Feu-la servir des d'un ViewModel.

---

*Per reiniciar les dades de la BD `biblioteca` en qualsevol moment: torneu a executar `biblioteca.sql`. Per reiniciar `biblioteca_cf`: `dotnet ef database drop` + `dotnet ef database update`.*
