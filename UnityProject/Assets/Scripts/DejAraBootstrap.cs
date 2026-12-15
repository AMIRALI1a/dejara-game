using System;
using System.Collections.Generic;
using UnityEngine;
using UnityEngine.EventSystems;
using UnityEngine.UI;

namespace DejAra
{
    /// <summary>
    /// Runtime-generated first Unity port of the existing Godot prototype.
    /// The Godot source remains the specification: 44x44 cells, 3-cell border,
    /// original footprints, starting coordinates, fixed 33/45 degree camera,
    /// inverse one-finger pan and midpoint-anchored pinch zoom.
    /// </summary>
    public sealed class DejAraBootstrap : MonoBehaviour
    {
        public const int BoardSize = 44;
        public const int BorderCells = 3;
        private const float Elevation = 33f;
        private const float Azimuth = 45f;
        private const float SceneryMargin = 14f;
        private const float MinZoomRatio = 0.36f;

        private static readonly Dictionary<string, Vector2Int> Footprints =
            new Dictionary<string, Vector2Int>
            {
                {"Citadel", new Vector2Int(4,4)}, {"ArmyCamp", new Vector2Int(4,4)},
                {"Cannon", new Vector2Int(3,3)}, {"ArcherTower", new Vector2Int(3,3)},
                {"GoldMine", new Vector2Int(3,3)}, {"ElixirCollector", new Vector2Int(3,3)},
                {"GoldStorage", new Vector2Int(3,3)}, {"ElixirStorage", new Vector2Int(3,3)},
                {"Barracks", new Vector2Int(3,3)}, {"Laboratory", new Vector2Int(3,3)},
                {"BuilderHut", new Vector2Int(2,2)}, {"Wall", new Vector2Int(1,1)},
                {"Trap", new Vector2Int(1,1)}, {"Decoration", new Vector2Int(1,1)}
            };

        private static readonly Dictionary<int, Dictionary<string, int>> TownHallLimits =
            new Dictionary<int, Dictionary<string, int>>
            {
                {1, new Dictionary<string, int>
                    {
                        {"GoldMine",1},{"ElixirCollector",1},{"GoldStorage",1},{"ElixirStorage",1},
                        {"Barracks",1},{"ArmyCamp",1},{"Cannon",2},{"BuilderHut",2}
                    }}
            };

        private static readonly Dictionary<string, float> BuildingHeights =
            new Dictionary<string, float>
            {
                {"Citadel",5.6f},{"GoldMine",2.2f},{"ElixirCollector",2.5f},
                {"GoldStorage",2.8f},{"ElixirStorage",2.2f},{"Barracks",2.8f},
                {"ArmyCamp",1.4f},{"BuilderHut",1.3f}
            };

        private static readonly Dictionary<uint, Material> SharedMaterials = new Dictionary<uint, Material>();
        private int citadelLevel = 1;
        private int buildingSerial = 0;
        private int movingFingerId = -1;

        private static readonly (string type, Vector2Int cell)[] StartingVillage =
        {
            ("Citadel", new Vector2Int(20,20)),
            ("GoldMine", new Vector2Int(13,18)),
            ("ElixirCollector", new Vector2Int(28,18)),
            ("GoldStorage", new Vector2Int(14,25)),
            ("ElixirStorage", new Vector2Int(27,25)),
            ("Barracks", new Vector2Int(20,28)),
            ("ArmyCamp", new Vector2Int(20,13)),
            ("BuilderHut", new Vector2Int(10,22)),
            ("BuilderHut", new Vector2Int(32,22))
        };

        private sealed class Building
        {
            public string id, type;
            public Vector2Int origin, size;
            public GameObject root;
        }

        private readonly Dictionary<Vector2Int, string> occupied = new Dictionary<Vector2Int, string>();
        private readonly List<Building> buildings = new List<Building>();
        private readonly Dictionary<string, Building> byId = new Dictionary<string, Building>();
        private readonly Dictionary<int, Vector2> touches = new Dictionary<int, Vector2>();
        private Transform worldRoot;
        private Camera cam;
        private Mesh gridMesh;
        private MeshFilter gridFilter;
        private MeshRenderer gridRenderer;
        private Material tileMaterial, markerMaterial;
        private GameObject marker;
        private Building selected, moving;
        private Vector2Int movingOrigin;
        private Vector3 grabOffset;
        private Vector2 dragStart;
        private bool draggingBuilding;
        private float pinchDistance, orthoSize, minOrtho, maxOrtho;
        private Vector3 targetPosition, rightAxis, forwardAxis, inertia;
        private float lastDragTime;
        private Vector3 lastDragVelocity;
        private Text selectedLabel;

        private void Start()
        {
            worldRoot = new GameObject("DejAraWorld").transform;
            BuildLighting();
            BuildLandscape();
            BuildGrid();
            BuildScenery();
            BuildStartingVillage();
            BuildCamera();
            BuildHud();
            RefreshGrid();
        }

        private void Update()
        {
            HandleTouch();
            if (touches.Count == 0 && moving == null && inertia.sqrMagnitude > 0.0025f)
            {
                targetPosition += inertia * Time.deltaTime;
                inertia *= Mathf.Exp(-5.5f * Time.deltaTime);
            }
            ClampCameraTarget();
            ApplyCamera();
        }

        private void BuildLighting()
        {
            RenderSettings.ambientMode = UnityEngine.Rendering.AmbientMode.Flat;
            RenderSettings.ambientLight = new Color(.78f,.82f,.72f);
            RenderSettings.fog = true;
            RenderSettings.fogColor = new Color(.55f,.68f,.48f);
            RenderSettings.fogMode = FogMode.Linear;
            RenderSettings.fogStartDistance = 95f;
            RenderSettings.fogEndDistance = 190f;
            var sun = new GameObject("WarmSun").AddComponent<Light>();
            sun.type = LightType.Directional;
            sun.color = new Color(1f,.91f,.76f);
            sun.intensity = 1.15f;
            sun.transform.rotation = Quaternion.Euler(48f,-32f,0f);
            sun.shadows = LightShadows.None;
        }

        private void BuildLandscape()
        {
            MakeCube("ScenicGround", new Vector3(22f,-.35f,22f), new Vector3(170f,.5f,170f), new Color(.31f,.48f,.29f), false);
            float half = BoardSize * .5f + BorderCells;
            float outer = half + 4f;
            Color path = new Color(.61f,.55f,.43f);
            MakeCube("PathNorth", new Vector3(22f,.015f,22f-half-2f), new Vector3(outer*2f,.08f,4f), path, false);
            MakeCube("PathSouth", new Vector3(22f,.015f,22f+half+2f), new Vector3(outer*2f,.08f,4f), path, false);
            MakeCube("PathWest", new Vector3(22f-half-2f,.015f,22f), new Vector3(4f,.08f,half*2f), path, false);
            MakeCube("PathEast", new Vector3(22f+half+2f,.015f,22f), new Vector3(4f,.08f,half*2f), path, false);
            MakeCube("BorderGrass", new Vector3(22f,.045f,22f), new Vector3(half*2f,.08f,half*2f), new Color(.25f,.40f,.24f), false);
        }

        private void BuildGrid()
        {
            var grid = new GameObject("BuildGrid_44x44");
            grid.transform.SetParent(worldRoot,false);
            gridFilter = grid.AddComponent<MeshFilter>();
            gridRenderer = grid.AddComponent<MeshRenderer>();
            tileMaterial = new Material(Shader.Find("Sprites/Default"));
            tileMaterial.color = Color.white;
            gridRenderer.sharedMaterial = tileMaterial;
            gridMesh = new Mesh { name = "44x44 colored cell mesh" };
            gridMesh.indexFormat = UnityEngine.Rendering.IndexFormat.UInt32;
            gridFilter.sharedMesh = gridMesh;
            var collider = grid.AddComponent<MeshCollider>();
            collider.sharedMesh = gridMesh;
        }

        private void RefreshGrid()
        {
            if (gridMesh == null) return;
            var vertices = new List<Vector3>(BoardSize*BoardSize*4);
            var colors = new List<Color>(BoardSize*BoardSize*4);
            var triangles = new List<int>(BoardSize*BoardSize*6);
            for (int z=0; z<BoardSize; z++)
            for (int x=0; x<BoardSize; x++)
            {
                int i=vertices.Count;
                vertices.Add(new Vector3(x,.105f,z));
                vertices.Add(new Vector3(x+1,.105f,z));
                vertices.Add(new Vector3(x+1,.105f,z+1));
                vertices.Add(new Vector3(x,.105f,z+1));
                Color c = occupied.ContainsKey(new Vector2Int(x,z))
                    ? new Color(.76f,.61f,.30f)
                    : (((x+z)&1)==0 ? new Color(.50f,.68f,.42f) : new Color(.44f,.61f,.37f));
                colors.Add(c); colors.Add(c); colors.Add(c); colors.Add(c);
                triangles.Add(i); triangles.Add(i+2); triangles.Add(i+1);
                triangles.Add(i); triangles.Add(i+3); triangles.Add(i+2);
            }
            gridMesh.Clear();
            gridMesh.SetVertices(vertices);
            gridMesh.SetColors(colors);
            gridMesh.SetTriangles(triangles,0);
            gridMesh.RecalculateNormals();
            BuildGridLines();
            if (gridFilter.GetComponent<MeshCollider>() != null)
            {
                var mc=gridFilter.GetComponent<MeshCollider>();
                mc.sharedMesh=null; mc.sharedMesh=gridMesh;
            }
        }

        private void BuildGridLines()
        {
            var old=worldRoot.Find("GridLines");
            if (old!=null) Destroy(old.gameObject);
            var go=new GameObject("GridLines");
            go.transform.SetParent(worldRoot,false);
            var mf=go.AddComponent<MeshFilter>();
            var mr=go.AddComponent<MeshRenderer>();
            var verts=new List<Vector3>();
            var tris=new List<int>();
            Color lineColor=new Color(.20f,.34f,.22f,.55f);
            var cols=new List<Color>();
            for(int i=0;i<=BoardSize;i++)
            {
                AddLineQuad(verts,tris,cols,new Vector3(i,.12f,0),new Vector3(i,.12f,BoardSize),.012f,lineColor);
                AddLineQuad(verts,tris,cols,new Vector3(0,.12f,i),new Vector3(BoardSize,.12f,i),.012f,lineColor);
            }
            var m=new Mesh {name="GridLinesMesh"};
            m.SetVertices(verts); m.SetTriangles(tris,0); m.SetColors(cols); m.RecalculateNormals();
            mf.sharedMesh=m;
            var mat=new Material(Shader.Find("Sprites/Default"));
            mr.sharedMaterial=mat;
        }

        private static void AddLineQuad(List<Vector3> v,List<int> t,List<Color> c,Vector3 a,Vector3 b,float w,Color col)
        {
            Vector3 side=(b-a).normalized;
            Vector3 offset=new Vector3(-side.z,0,side.x)*w;
            int n=v.Count;
            v.Add(a-offset);v.Add(a+offset);v.Add(b+offset);v.Add(b-offset);
            c.Add(col);c.Add(col);c.Add(col);c.Add(col);
            t.Add(n);t.Add(n+2);t.Add(n+1);t.Add(n);t.Add(n+3);t.Add(n+2);
        }

        private void BuildScenery()
        {
            var rng=new System.Random(4242);
            Vector3[] lakes={new Vector3(-30,0,8),new Vector3(72,0,40),new Vector3(32,0,-36),new Vector3(8,0,78)};
            float[] radii={7f,8f,6f,5.5f};
            for(int i=0;i<lakes.Length;i++)
            {
                var water=GameObject.CreatePrimitive(PrimitiveType.Cylinder);
                water.name="TurquoisePond";
                water.transform.SetParent(worldRoot,false);
                water.transform.position=lakes[i]+Vector3.up*.03f;
                water.transform.localScale=new Vector3(radii[i]*2f,.06f,radii[i]*2f);
                SetColor(water,new Color(.16f,.49f,.65f));
                Collider col=water.GetComponent<Collider>(); if(col) Destroy(col);
            }
            int made=0, attempts=0;
            while(made<260 && attempts<2600)
            {
                attempts++;
                float x=-52f+(float)rng.NextDouble()*148f;
                float z=-52f+(float)rng.NextDouble()*148f;
                float dx=Mathf.Abs(x-22f), dz=Mathf.Abs(z-22f);
                if(dx+dz>72f || (dx<31f && dz<31f)) continue;
                bool lake=false;
                for(int i=0;i<lakes.Length;i++)
                    if((new Vector2(x-lakes[i].x,z-lakes[i].z)).sqrMagnitude<(radii[i]+1.5f)*(radii[i]+1.5f)) lake=true;
                if(lake) continue;
                float scale=.8f+(float)rng.NextDouble()*.9f;
                CreateTree(new Vector3(x,0,z),scale,(float)rng.NextDouble());
                made++;
            }
            for(int i=0;i<24;i++)
            {
                float x=-46f+(float)rng.NextDouble()*136f;
                float z=-46f+(float)rng.NextDouble()*136f;
                if(Mathf.Abs(x-22f)<39f && Mathf.Abs(z-22f)<39f) continue;
                var hill=GameObject.CreatePrimitive(PrimitiveType.Sphere);
                hill.name="SoftDistantHill";
                hill.transform.SetParent(worldRoot,false);
                hill.transform.position=new Vector3(x,-1.8f,z);
                float r=5f+(float)rng.NextDouble()*6f;
                hill.transform.localScale=new Vector3(r,r*.42f,r);
                SetColor(hill,new Color(.30f,.45f,.28f));
                Collider col=hill.GetComponent<Collider>();if(col)Destroy(col);
            }
        }

        private void CreateTree(Vector3 pos,float scale,float variation)
        {
            var root=new GameObject("StylizedTree").transform;
            root.SetParent(worldRoot,false); root.position=pos; root.localScale=Vector3.one*scale;
            var trunk=GameObject.CreatePrimitive(PrimitiveType.Cylinder);
            trunk.transform.SetParent(root,false);trunk.transform.localPosition=new Vector3(0,.4f,0);
            trunk.transform.localScale=new Vector3(.16f,.42f,.16f);
            SetColor(trunk,new Color(.37f,.25f,.16f));
            var crown=GameObject.CreatePrimitive(PrimitiveType.Sphere);
            crown.transform.SetParent(root,false);crown.transform.localPosition=new Vector3(0,1.45f,0);
            crown.transform.localScale=new Vector3(1.25f,1.8f,1.25f);
            SetColor(crown,new Color(.15f+.08f*variation,.34f+.12f*variation,.19f+.06f*variation));
            foreach(var c in root.GetComponentsInChildren<Collider>()) Destroy(c);
        }

        private void BuildStartingVillage()
        {
            foreach(var entry in StartingVillage) TryPlace(entry.type,entry.cell);
        }

        public bool CanPlaceBuilding(string type,Vector2Int origin) { return CanPlace(type,origin); }
        public bool TryPlaceBuilding(string type,Vector2Int origin) { return TryPlace(type,origin); }
        public Vector2Int GetBuildingFootprint(string type)
        {
            return Footprints.ContainsKey(type) ? Footprints[type] : Vector2Int.zero;
        }
        public int GetBuildingLimit(string type)
        {
            Dictionary<string,int> limits;
            int value;
            return TownHallLimits.TryGetValue(citadelLevel,out limits) && limits.TryGetValue(type,out value) ? value : 0;
        }
        public int CountBuildings(string type)
        {
            int count=0;
            foreach(var building in buildings) if(building.type==type) count++;
            return count;
        }
        public bool RemoveBuilding(string id)
        {
            Building b;
            if(!byId.TryGetValue(id,out b)) return false;
            foreach(var cell in Cells(b.origin,b.size)) occupied.Remove(cell);
            buildings.Remove(b); byId.Remove(id);
            if(selected==b) { selected=null; if(marker) marker.SetActive(false); if(selectedLabel) selectedLabel.text=""; }
            Destroy(b.root);
            RefreshGrid();
            return true;
        }

        private bool CanPlace(string type,Vector2Int origin,string ignoreId=null)
        {
            if(!Footprints.ContainsKey(type)) return false;
            Vector2Int size=Footprints[type];
            for(int z=origin.y;z<origin.y+size.y;z++)
            for(int x=origin.x;x<origin.x+size.x;x++)
            {
                if(x<0||z<0||x>=BoardSize||z>=BoardSize) return false;
                string occupant;
                if(occupied.TryGetValue(new Vector2Int(x,z),out occupant)&&occupant!=ignoreId) return false;
            }
            return true;
        }

        private bool TryPlace(string type,Vector2Int origin)
        {
            if(!CanPlace(type,origin)) return false;
            Vector2Int size=Footprints[type];
            string id=type+"_"+(++buildingSerial).ToString("000");
            var root=CreateBuildingVisual(type);
            root.name=id;root.transform.SetParent(worldRoot,false);
            root.transform.position=new Vector3(origin.x+size.x*.5f,.1f,origin.y+size.y*.5f);
            var b=new Building{id=id,type=type,origin=origin,size=size,root=root};
            buildings.Add(b);byId[id]=b;
            for(int z=origin.y;z<origin.y+size.y;z++)
            for(int x=origin.x;x<origin.x+size.x;x++) occupied[new Vector2Int(x,z)]=id;
            return true;
        }

        private GameObject CreateBuildingVisual(string type)
        {
            var root=new GameObject(type);
            Color stone=new Color(.77f,.70f,.56f), pale=new Color(.91f,.84f,.68f);
            Color gold=new Color(.91f,.67f,.27f), teal=new Color(.08f,.54f,.59f);
            switch(type)
            {
                case "Citadel":
                    Part(root,PrimitiveType.Cube,new Vector3(0,.14f,0),new Vector3(3.82f,.28f,3.82f),new Color(.44f,.39f,.31f));
                    Part(root,PrimitiveType.Cube,new Vector3(0,1.16f,0),new Vector3(3.34f,1.58f,3.34f),stone);
                    Part(root,PrimitiveType.Cube,new Vector3(0,2.9f,0),new Vector3(1.9f,1.72f,1.9f),pale);
                    Part(root,PrimitiveType.Cube,new Vector3(0,3.84f,0),new Vector3(2.12f,.16f,2.12f),gold);
                    Part(root,PrimitiveType.Sphere,new Vector3(0,4.47f,0),new Vector3(1.92f,1.28f,1.92f),teal);
                    Part(root,PrimitiveType.Cube,new Vector3(0,5.34f,0),new Vector3(.12f,.52f,.12f),gold);
                    foreach(float x in new[]{-1.34f,1.34f}) foreach(float z in new[]{-1.34f,1.34f})
                    {
                        Part(root,PrimitiveType.Cube,new Vector3(x,1.62f,z),new Vector3(.72f,2.25f,.72f),pale);
                        Part(root,PrimitiveType.Cylinder,new Vector3(x,3.24f,z),new Vector3(.7f,.48f,.7f),teal);
                    }
                    Part(root,PrimitiveType.Cube,new Vector3(0,.96f,1.68f),new Vector3(.78f,1.28f,.1f),new Color(.19f,.20f,.19f));
                    break;
                case "Cannon":
                    Part(root,PrimitiveType.Cylinder,new Vector3(0,.16f,0),new Vector3(2.7f,.32f,2.7f),new Color(.52f,.46f,.36f));
                    Part(root,PrimitiveType.Cylinder,new Vector3(0,.78f,0),new Vector3(1.7f,.95f,1.7f),stone);
                    Part(root,PrimitiveType.Cylinder,new Vector3(0,1.35f,.48f),new Vector3(.48f,.42f,1.55f),new Color(.25f,.27f,.29f));
                    Part(root,PrimitiveType.Cube,new Vector3(0,1.35f,1.05f),new Vector3(.38f,.34f,.18f),gold);
                    break;
                case "ArcherTower":
                    Part(root,PrimitiveType.Cylinder,new Vector3(0,.16f,0),new Vector3(2.6f,.32f,2.6f),new Color(.52f,.46f,.36f));
                    Part(root,PrimitiveType.Cylinder,new Vector3(0,1.05f,0),new Vector3(1.0f,1.8f,1.0f),stone);
                    Part(root,PrimitiveType.Cube,new Vector3(0,2.05f,0),new Vector3(2.5f,.22f,2.5f),gold);
                    foreach(float x in new[]{-.95f,.95f}) foreach(float z in new[]{-.95f,.95f})
                        Part(root,PrimitiveType.Cylinder,new Vector3(x,2.9f,z),new Vector3(.16f,1.65f,.16f),new Color(.42f,.28f,.17f));
                    Part(root,PrimitiveType.Cube,new Vector3(0,3.8f,0),new Vector3(2.15f,.18f,2.15f),teal);
                    break;
                case "Laboratory":
                    Part(root,PrimitiveType.Cylinder,new Vector3(0,.12f,0),new Vector3(2.7f,.24f,2.7f),new Color(.52f,.46f,.36f));
                    Part(root,PrimitiveType.Cylinder,new Vector3(0,.95f,0),new Vector3(2.0f,1.5f,2.0f),pale);
                    Part(root,PrimitiveType.Sphere,new Vector3(0,1.95f,0),new Vector3(1.55f,.95f,1.55f),teal);
                    Part(root,PrimitiveType.Cylinder,new Vector3(0,2.55f,0),new Vector3(.2f,.42f,.2f),gold);
                    break;
                case "Wall":
                    Part(root,PrimitiveType.Cube,new Vector3(0,.45f,0),new Vector3(.94f,.9f,.94f),stone);
                    Part(root,PrimitiveType.Cube,new Vector3(0,.94f,0),new Vector3(1f,.12f,1f),gold);
                    break;
                case "Trap":
                    Part(root,PrimitiveType.Cube,new Vector3(0,.08f,0),new Vector3(.85f,.16f,.85f),new Color(.35f,.28f,.20f));
                    Part(root,PrimitiveType.Cylinder,new Vector3(0,.28f,0),new Vector3(.42f,.4f,.42f),new Color(.76f,.24f,.18f));
                    break;
                case "Decoration":
                    Part(root,PrimitiveType.Cylinder,new Vector3(0,.12f,0),new Vector3(.9f,.24f,.9f),gold);
                    Part(root,PrimitiveType.Sphere,new Vector3(0,.75f,0),new Vector3(.55f,1.1f,.55f),teal);
                    break;
                case "GoldMine":
                    Part(root,PrimitiveType.Cube,new Vector3(0,.1f,0),new Vector3(2.7f,.2f,2.7f),new Color(.52f,.46f,.36f));
                    Part(root,PrimitiveType.Cube,new Vector3(-.15f,.65f,.1f),new Vector3(1.9f,.9f,1.6f),new Color(.38f,.33f,.29f));
                    Part(root,PrimitiveType.Cube,new Vector3(.1f,1.3f,0),new Vector3(1.1f,.6f,1f),new Color(.38f,.33f,.29f));
                    for(int i=0;i<4;i++) Part(root,PrimitiveType.Cube,new Vector3((i%2==0?-.7f:.7f),.5f+(i==3?1.1f:0),i<2?.95f:-.5f),new Vector3(.38f,.32f,.34f),gold);
                    break;
                case "ElixirCollector":
                    Part(root,PrimitiveType.Cylinder,new Vector3(0,.45f,0),new Vector3(2.3f,.5f,2.3f),stone);
                    Part(root,PrimitiveType.Cylinder,new Vector3(0,.72f,0),new Vector3(1.96f,.06f,1.96f),new Color(.62f,.22f,.78f));
                    Part(root,PrimitiveType.Sphere,new Vector3(0,2f,0),new Vector3(.72f,.72f,.72f),new Color(.62f,.22f,.78f));
                    break;
                case "GoldStorage":
                    Part(root,PrimitiveType.Cube,new Vector3(0,.8f,0),new Vector3(2.1f,1.2f,2.1f),stone);
                    Part(root,PrimitiveType.Sphere,new Vector3(0,2.05f,0),new Vector3(1.7f,1.2f,1.7f),gold);
                    Part(root,PrimitiveType.Cube,new Vector3(0,.6f,1.06f),new Vector3(.6f,.8f,.08f),new Color(.19f,.20f,.19f));
                    break;
                case "ElixirStorage":
                    foreach(Vector3 p in new[]{new Vector3(-.62f,.85f,-.45f),new Vector3(.62f,.85f,-.35f),new Vector3(0,.85f,.62f)})
                    {
                        Part(root,PrimitiveType.Cylinder,p,new Vector3(.92f,1.3f,.92f),new Color(.62f,.35f,.22f));
                        Part(root,PrimitiveType.Sphere,p+Vector3.up*.7f,new Vector3(.88f,.5f,.88f),new Color(.62f,.22f,.78f));
                    }
                    break;
                case "Barracks":
                    Part(root,PrimitiveType.Cube,new Vector3(0,.7f,0),new Vector3(2.3f,1f,1.9f),stone);
                    Part(root,PrimitiveType.Cube,new Vector3(0,1.28f,0),new Vector3(2.6f,.18f,2.2f),new Color(.55f,.22f,.18f));
                    Part(root,PrimitiveType.Cube,new Vector3(0,1.46f,0),new Vector3(1.9f,.18f,1.6f),new Color(.55f,.22f,.18f));
                    Part(root,PrimitiveType.Cube,new Vector3(1.27f,2.4f,-.7f),new Vector3(.5f,.3f,.04f),teal);
                    break;
                case "ArmyCamp":
                    Part(root,PrimitiveType.Cylinder,new Vector3(0,.06f,0),new Vector3(3.7f,.12f,3.7f),new Color(.72f,.64f,.46f));
                    Part(root,PrimitiveType.Cylinder,new Vector3(-.95f,.72f,-.75f),new Vector3(.08f,1.2f,.08f),new Color(.18f,.28f,.55f));
                    Part(root,PrimitiveType.Cylinder,new Vector3(.95f,.72f,-.5f),new Vector3(.08f,1.2f,.08f),teal);
                    Part(root,PrimitiveType.Cylinder,new Vector3(0,.72f,1f),new Vector3(.08f,1.2f,.08f),new Color(.8f,.55f,.25f));
                    Part(root,PrimitiveType.Sphere,new Vector3(0,.38f,0),new Vector3(.4f,.4f,.4f),new Color(.98f,.55f,.12f));
                    break;
                case "BuilderHut":
                    Part(root,PrimitiveType.Cube,new Vector3(0,.55f,0),new Vector3(1.2f,.8f,1.1f),new Color(.72f,.44f,.32f));
                    Part(root,PrimitiveType.Cube,new Vector3(0,1.02f,0),new Vector3(1.5f,.14f,1.3f),new Color(.42f,.28f,.17f));
                    break;
                default:
                    Vector2Int size=Footprints[type];
                    Part(root,PrimitiveType.Cube,new Vector3(0,.6f,0),new Vector3(size.x-.4f,1.2f,size.y-.4f),stone);
                    break;
            }
            var box=root.AddComponent<BoxCollider>();
            float hitHeight=BuildingHeights.ContainsKey(type)?BuildingHeights[type]:2.4f;
            box.center=new Vector3(0,hitHeight*.5f,0);
            box.size=new Vector3(Footprints[type].x,hitHeight,Footprints[type].y);
            return root;
        }

        private static void Part(GameObject root,PrimitiveType primitive,Vector3 pos,Vector3 scale,Color color)
        {
            var part=GameObject.CreatePrimitive(primitive);
            part.transform.SetParent(root.transform,false);
            part.transform.localPosition=pos;
            part.transform.localScale=scale;
            SetColor(part,color);
            var col=part.GetComponent<Collider>();if(col)Destroy(col);
        }

        private static void SetColor(GameObject go,Color color)
        {
            var renderer=go.GetComponent<Renderer>();
            if(!renderer)return;
            Color32 c=color;
            uint key=((uint)c.r<<24)|((uint)c.g<<16)|((uint)c.b<<8)|c.a;
            Material mat;
            if(!SharedMaterials.TryGetValue(key,out mat))
            {
                mat=new Material(Shader.Find("Standard"));
                mat.color=color;
                mat.SetFloat("_Glossiness",.18f);
                mat.enableInstancing=true;
                SharedMaterials[key]=mat;
            }
            renderer.sharedMaterial=mat;
        }

        private static GameObject MakeCube(string name,Vector3 pos,Vector3 scale,Color color,bool collider)
        {
            var go=GameObject.CreatePrimitive(PrimitiveType.Cube);
            go.name=name;go.transform.position=pos;go.transform.localScale=scale;
            SetColor(go,color);
            if(!collider){var c=go.GetComponent<Collider>();if(c)Destroy(c);}
            return go;
        }

        private void BuildCamera()
        {
            var go=new GameObject("StrategyCamera");
            cam=go.AddComponent<Camera>();
            cam.orthographic=true;cam.nearClipPlane=1f;cam.farClipPlane=400f;
            cam.backgroundColor=new Color(.30f,.46f,.27f);
            targetPosition=new Vector3(22f,0,22f);
            float az=Azimuth*Mathf.Deg2Rad;
            rightAxis=new Vector3(Mathf.Cos(az),0,-Mathf.Sin(az));
            forwardAxis=new Vector3(-Mathf.Sin(az),0,-Mathf.Cos(az));
            RecalculateZoom(true);
            ApplyCamera();
        }

        private void RecalculateZoom(bool reset)
        {
            float aspect=Mathf.Max((float)Screen.width/Mathf.Max(Screen.height,1),.5f);
            float half=(BoardSize*.5f+BorderCells)*Mathf.Sqrt(2f);
            float fitHeight=2f*half*Mathf.Sin(Elevation*Mathf.Deg2Rad)*1.04f;
            float fitWidth=2f*half/aspect;
            maxOrtho=Mathf.Max(fitHeight,fitWidth);
            minOrtho=maxOrtho*MinZoomRatio;
            orthoSize=reset?maxOrtho:Mathf.Clamp(orthoSize,minOrtho,maxOrtho*1.05f);
        }

        private void ApplyCamera()
        {
            if(!cam)return;
            cam.orthographicSize=orthoSize;
            Vector3 direction=new Vector3(Mathf.Cos(Elevation*Mathf.Deg2Rad)*Mathf.Sin(Azimuth*Mathf.Deg2Rad),
                Mathf.Sin(Elevation*Mathf.Deg2Rad),
                Mathf.Cos(Elevation*Mathf.Deg2Rad)*Mathf.Cos(Azimuth*Mathf.Deg2Rad)).normalized;
            cam.transform.position=targetPosition+direction*150f;
            cam.transform.rotation=Quaternion.LookRotation(targetPosition-cam.transform.position,Vector3.up);
        }

        private void ClampCameraTarget()
        {
            if(!cam)return;
            float aspect=Mathf.Max((float)Screen.width/Mathf.Max(Screen.height,1),.5f);
            float elev=Elevation*Mathf.Deg2Rad;
            float halfWidth=orthoSize*aspect*.5f;
            float halfHeight=orthoSize*.5f/Mathf.Max(Mathf.Sin(elev),.1f);
            float sceneryHalf=(BoardSize*.5f+BorderCells)*Mathf.Sqrt(2f)+SceneryMargin;
            float u=Mathf.Clamp(Vector3.Dot(targetPosition-new Vector3(22,0,22),rightAxis),-Mathf.Max(sceneryHalf-halfWidth,0),Mathf.Max(sceneryHalf-halfWidth,0));
            float v=Mathf.Clamp(Vector3.Dot(targetPosition-new Vector3(22,0,22),forwardAxis),-Mathf.Max(sceneryHalf-halfHeight,0),Mathf.Max(sceneryHalf-halfHeight,0));
            targetPosition=new Vector3(22,0,22)+rightAxis*u+forwardAxis*v;
        }

        private Vector3? ScreenGround(Vector2 point)
        {
            Ray ray=cam.ScreenPointToRay(new Vector3(point.x,Screen.height-point.y,0));
            Plane plane=new Plane(Vector3.up,Vector3.zero);
            float distance;
            return plane.Raycast(ray,out distance)?(Vector3?)ray.GetPoint(distance):null;
        }

        private void HandleTouch()
        {
            if(Input.touchCount==0)
            {
                if(touches.Count>0) touches.Clear();
                return;
            }
            for(int i=0;i<Input.touchCount;i++)
            {
                Touch t=Input.GetTouch(i);
                Vector2 p=t.position;
                p.y=Screen.height-p.y;
                if(t.phase==TouchPhase.Began)
                {
                    if(moving!=null) continue;
                    touches[t.fingerId]=p;
                    if(Input.touchCount==1 && TryBeginBuildingDrag(p,t.fingerId)) continue;
                    inertia=Vector3.zero;
                    if(touches.Count==2)
                    {
                        var e=GetTouchPair();
                        pinchDistance=Vector2.Distance(e.Item1,e.Item2);
                    }
                }
                else if(t.phase==TouchPhase.Moved || t.phase==TouchPhase.Stationary)
                {
                    Vector2 old=touches.ContainsKey(t.fingerId)?touches[t.fingerId]:p;
                    touches[t.fingerId]=p;
                    if(moving!=null)
                    {
                        if(t.fingerId==movingFingerId)
                        {
                            if(Vector2.Distance(p,dragStart)>14f) draggingBuilding=true;
                            if(draggingBuilding) MoveBuilding(p);
                        }
                    }
                    else if(touches.Count>=2) UpdatePinch();
                    else Pan(old,p);
                }
                else if(t.phase==TouchPhase.Ended || t.phase==TouchPhase.Canceled)
                {
                    if(moving!=null && t.fingerId==movingFingerId) EndBuildingDrag();
                    touches.Remove(t.fingerId);
                    if(touches.Count<2)pinchDistance=0;
                }
            }
        }

        private (Vector2,Vector2) GetTouchPair()
        {
            var it=touches.GetEnumerator();it.MoveNext();Vector2 a=it.Current.Value;it.MoveNext();return(a,it.Current.Value);
        }

        private void Pan(Vector2 from,Vector2 to)
        {
            Vector3? a=ScreenGround(from),b=ScreenGround(to);
            if(!a.HasValue||!b.HasValue)return;
            Vector3 shift=a.Value-b.Value;
            shift.y=0;targetPosition+=shift;
            float dt=Mathf.Max(Time.deltaTime,.001f);
            inertia=Vector3.ClampMagnitude(shift/dt,140f);
        }

        private void UpdatePinch()
        {
            if(touches.Count<2)return;
            var pair=GetTouchPair();
            float distance=Vector2.Distance(pair.Item1,pair.Item2);
            Vector2 midpoint=(pair.Item1+pair.Item2)*.5f;
            if(pinchDistance>1f&&distance>1f)
            {
                Vector3? before=ScreenGround(midpoint);
                orthoSize=Mathf.Clamp(orthoSize*pinchDistance/distance,minOrtho*.88f,maxOrtho*1.05f);
                cam.orthographicSize=orthoSize;
                Vector3? after=ScreenGround(midpoint);
                if(before.HasValue&&after.HasValue)
                {
                    Vector3 shift=before.Value-after.Value;shift.y=0;targetPosition+=shift;
                }
            }
            pinchDistance=distance;
        }

        private bool TryBeginBuildingDrag(Vector2 screen,int fingerId)
        {
            Ray ray=cam.ScreenPointToRay(screen);
            RaycastHit hit;
            if(!Physics.Raycast(ray,out hit,500f))
            {
                selected=null;
                if(marker)marker.SetActive(false);
                if(selectedLabel)selectedLabel.text="";
                return false;
            }
            Building b=null;
            foreach(var candidate in buildings)
                if(hit.transform==candidate.root.transform||hit.transform.IsChildOf(candidate.root.transform)){b=candidate;break;}
            if(b==null)
            {
                selected=null;
                if(marker)marker.SetActive(false);
                if(selectedLabel)selectedLabel.text="";
                return false;
            }
            selected=b;moving=b;movingFingerId=fingerId;movingOrigin=b.origin;dragStart=screen;draggingBuilding=false;
            Vector3? ground=ScreenGround(screen);
            grabOffset=ground.HasValue?b.root.transform.position-ground.Value:Vector3.zero;
            if(selectedLabel)selectedLabel.text=PersianName(b.type)+"  •  "+b.size.x+" × "+b.size.y;
            SetMarker(b.origin,b.size,new Color(1f,.88f,.24f,.45f));
            return true;
        }

        private void MoveBuilding(Vector2 screen)
        {
            Vector3? ground=ScreenGround(screen);if(!ground.HasValue)return;
            Vector3 center=ground.Value+grabOffset;
            Vector2Int origin=new Vector2Int(Mathf.RoundToInt(center.x-moving.size.x*.5f),Mathf.RoundToInt(center.z-moving.size.y*.5f));
            moving.root.transform.position=new Vector3(origin.x+moving.size.x*.5f,.45f,origin.y+moving.size.y*.5f);
            bool valid=CanPlace(moving.type,origin,moving.id);
            SetMarker(origin,moving.size,valid?new Color(.2f,.9f,.3f,.5f):new Color(.95f,.2f,.2f,.5f));
            movingOrigin=valid?origin:movingOrigin;
        }

        private void EndBuildingDrag()
        {
            if(draggingBuilding && movingOrigin!=moving.origin)
            {
                foreach(var cell in Cells(moving.origin,moving.size))occupied.Remove(cell);
                moving.origin=movingOrigin;
                foreach(var cell in Cells(moving.origin,moving.size))occupied[cell]=moving.id;
                RefreshGrid();
            }
            moving.root.transform.position=new Vector3(moving.origin.x+moving.size.x*.5f,.1f,moving.origin.y+moving.size.y*.5f);
            SetMarker(moving.origin,moving.size,new Color(1f,.88f,.24f,.45f));
            moving=null;movingFingerId=-1;draggingBuilding=false;
        }

        private static IEnumerable<Vector2Int> Cells(Vector2Int o,Vector2Int s)
        {
            for(int z=o.y;z<o.y+s.y;z++)for(int x=o.x;x<o.x+s.x;x++)yield return new Vector2Int(x,z);
        }

        private void SetMarker(Vector2Int origin,Vector2Int size,Color color)
        {
            if(!marker)
            {
                marker=GameObject.CreatePrimitive(PrimitiveType.Cube);
                marker.name="SelectionMarker";
                var c=marker.GetComponent<Collider>();if(c)Destroy(c);
                markerMaterial=new Material(Shader.Find("Standard"));
                markerMaterial.SetFloat("_Mode",3);
                markerMaterial.SetInt("_SrcBlend",(int)UnityEngine.Rendering.BlendMode.SrcAlpha);
                markerMaterial.SetInt("_DstBlend",(int)UnityEngine.Rendering.BlendMode.OneMinusSrcAlpha);
                markerMaterial.SetInt("_ZWrite",0);
                markerMaterial.EnableKeyword("_ALPHABLEND_ON");
                markerMaterial.renderQueue=3000;
                marker.GetComponent<Renderer>().sharedMaterial=markerMaterial;
            }
            marker.transform.position=new Vector3(origin.x+size.x*.5f,.18f,origin.y+size.y*.5f);
            marker.transform.localScale=new Vector3(size.x,.025f,size.y);
            markerMaterial.color=color;
            marker.SetActive(true);
        }

        private void BuildHud()
        {
            var canvasGo=new GameObject("HUD");
            var canvas=canvasGo.AddComponent<Canvas>();canvas.renderMode=RenderMode.ScreenSpaceOverlay;
            var scaler=canvasGo.AddComponent<CanvasScaler>();scaler.uiScaleMode=CanvasScaler.ScaleMode.ScaleWithScreenSize;
            scaler.referenceResolution=new Vector2(720,1280);
            canvasGo.AddComponent<GraphicRaycaster>();
            AddHudText(canvas.transform,"DEJARA  /  دژآرا",new Vector2(18,-24),22,TextAnchor.UpperLeft);
            AddHudText(canvas.transform,"ارگ مرکزی سطح ۱  •  زمین ۴۴ × ۴۴",new Vector2(18,-56),14,TextAnchor.UpperLeft);
            selectedLabel=AddHudText(canvas.transform,"",new Vector2(18,-84),16,TextAnchor.UpperLeft);
            AddHudText(canvas.transform,"کشیدن روی ساختمان: جابه‌جایی  •  کشیدن روی زمین: حرکت دوربین  •  دو انگشت: زوم",
                new Vector2(0,24),12,TextAnchor.LowerCenter,true);
        }

        private static Text AddHudText(Transform parent,string value,Vector2 anchored,int size,TextAnchor align,bool bottom=false)
        {
            var go=new GameObject("Label");go.transform.SetParent(parent,false);
            var rect=go.AddComponent<RectTransform>();
            rect.anchorMin=bottom?new Vector2(0,0):new Vector2(0,1);
            rect.anchorMax=bottom?new Vector2(1,0):new Vector2(0,1);
            rect.pivot=bottom?new Vector2(.5f,0):new Vector2(0,1);
            rect.anchoredPosition=anchored;rect.sizeDelta=bottom?new Vector2(-24,34):new Vector2(560,32);
            var text=go.AddComponent<Text>();text.text=value;text.font=Resources.GetBuiltinResource<Font>("Arial.ttf");
            text.fontSize=size;text.color=new Color(1f,.97f,.84f);text.alignment=align;
            text.horizontalOverflow=HorizontalWrapMode.Wrap;text.verticalOverflow=VerticalWrapMode.Overflow;
            return text;
        }

        private static string PersianName(string type)
        {
            switch(type)
            {
                case "Citadel":return "ارگ مرکزی";
                case "GoldMine":return "معدن زر";
                case "ElixirCollector":return "چشمه اکسیر";
                case "GoldStorage":return "گنجینه زر";
                case "ElixirStorage":return "خمره اکسیر";
                case "Barracks":return "پادگان";
                case "ArmyCamp":return "اردوگاه";
                case "Cannon":return "برج توپ";
                case "BuilderHut":return "کارگاه استادکار";
                default:return type;
            }
        }
    }
}
