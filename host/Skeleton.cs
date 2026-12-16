using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.IO;

// Offline Rive transform clips. Times are in seconds, rotations in radians.
sealed class Skeleton:IDisposable {
 readonly Bitmap atlas;
 readonly float[] keys;
 readonly int[] lengths={192,175,1182,60,1176};
 readonly double[] durations={3.2,2.92,19.7,1,19.6};
 readonly float[] pose=new float[45],last=new float[45],start=new float[45];
 double previous=-10,change=-10;
 int old=-1;
 public Skeleton(string dir){
  atlas=new Bitmap(Path.Combine(dir,"kitten.png"));
  var bytes=File.ReadAllBytes(Path.Combine(dir,"kitten.motion"));
  int count=0;foreach(var n in lengths)count+=n+1;
  if(bytes.Length!=count*45*4)throw new InvalidDataException("Corrupt motion data");
  keys=new float[count*45];Buffer.BlockCopy(bytes,0,keys,0,bytes.Length);
 }
 public void Dispose(){atlas.Dispose();}
 void Sample(int clip,double t,double now){
  int offset=0;
  for(int i=0;i<clip;i++)offset+=lengths[i]+1;
  double f=Math.Max(0,Math.Min(1,t/durations[clip]))*lengths[clip];
  int k=Math.Min((int)f,lengths[clip]-1);
  float u=(float)(f-k);
  if(old!=clip){
   Array.Copy(last,start,45);change=now;old=clip;
  }
  if(now-previous>.2||now<=previous)change=-10;
  float weight=(float)Math.Min(1,(now-change)/.21);
  weight=weight*weight*(3-2*weight);
  for(int i=0;i<45;i++){
   int j=(offset+k)*45+i;
   float value=keys[j]+(keys[j+45]-keys[j])*u;
   last[i]=pose[i]=start[i]+(value-start[i])*weight;
  }
  previous=now;
 }
 void Sprite(Graphics g,Rectangle src,float x,float y,float w,float h,float radians,float ox=.5f,float oy=.5f){
  var saved=g.Save();
  g.TranslateTransform(x,y);g.RotateTransform(radians*57.29578f);
  g.DrawImage(atlas,new RectangleF(-w*ox,-h*oy,w,h),src,GraphicsUnit.Pixel);
  g.Restore(saved);
 }
 static float Dist(float x,float y){return (float)Math.Sqrt(x*x+y*y);}
 void Leg(Graphics g,int leg){
  int i=12+6*leg;
  float x=pose[i],y=pose[i+1],ex=pose[i+2],ey=pose[i+3],px=pose[i+4],py=pose[i+5];
  // The upper arm sits behind the chest. Flexion is solved at the elbow.
  float len=Dist(px-ex,py-ey);
  float angle=(float)Math.Atan2(ey-y,ex-x)-1.5707963f;
  if(leg!=3||pose[40]<.04f)Sprite(g,new Rectangle(594,626,160,294),(x+ex)/2,(y+ey)/2,22,Dist(ex-x,ey-y)+14,angle);
  float a=(float)Math.Atan2(py-ey,px-ex)-1.5707963f;
  if(leg==3&&pose[40]>=.04f){
    float lift=Math.Min(1,pose[40]*1.5f);
    ex+=(pose[6]-7-ex)*lift;ey+=(pose[7]+39-ey)*lift;
    len=Dist(px-ex,py-ey);a=(float)Math.Atan2(py-ey,px-ex)-1.5707963f;
  }
  Sprite(g,new Rectangle(594,626,160,294),px,py,23,len+17,a,.50f,.78f);
 }
 void Head(Graphics g){
  var saved=g.Save();
  g.TranslateTransform(pose[6],pose[7]);g.RotateTransform(57.29578f*pose[8]);
  float open=pose[36],yawn=pose[37],lick=pose[38],lap=pose[39];
  RectangleF box=new RectangleF(-39,-33,78,66);
  g.DrawImage(atlas,box,new RectangleF(541,85,463,384),GraphicsUnit.Pixel);
  if(open>.015f){
   var state=g.Save();
   using(var mask=new GraphicsPath()){
    foreach(float cx in new[]{-6.8f,21f}){
     float cy=4.9f+2*(1-open);
     mask.AddEllipse(cx-8,cy-7.2f*open,16,14.4f*open);
    }
    g.SetClip(mask);
    g.DrawImage(atlas,box,new RectangleF(31,84,463,384),GraphicsUnit.Pixel);
   }
   g.Restore(state);
  }
  if(yawn>.01f){
   var state=g.Save();
   using(var mask=new GraphicsPath()){
    mask.AddEllipse(-3,12,23,19);
    g.SetClip(mask);
    g.DrawImage(atlas,new RectangleF(-3,12,23,2+16*yawn),new RectangleF(1266,297,135,144),GraphicsUnit.Pixel);
   }
   g.Restore(state);
  }
  float tongue=lick;
  if(tongue>.02f){
   using(var pink=new SolidBrush(Color.FromArgb(241,127,120)))
   using(var line=new Pen(Color.FromArgb(170,91,73),.55f)){
    var r=new RectangleF(5.3f,14.5f,6.2f,1.2f+8*tongue);
    g.FillEllipse(pink,r);g.DrawArc(line,r,0,180);
   }
  }
  g.Restore(saved);
 }
 public void Sip(Graphics g){
  if(pose[42]<.9f||pose[39]<.01f)return;
  // The tongue is in front of the back rim, but above the front edge.
  float x=pose[6]+5.7f,y=pose[7]+14.8f;
  float l=1.5f+pose[39]*12.1f;
  using(var pink=new SolidBrush(Color.FromArgb(243,137,133)))
  using(var outline=new Pen(Color.FromArgb(173,93,70),.65f)){
   g.FillEllipse(pink,x-3.6f,y,7.2f,l);
   g.DrawArc(outline,x-3.6f,y,7.2f,l,0,180);
  }
 }
 public bool Paint(Graphics g,double time,double d,double awake,double rest){
  int clip=d<19.6?4:rest>=1?0:rest>=0?3:awake<2.92?1:2;
  Sample(clip,clip==0?time%3.2:clip==1?awake:clip==2?(awake-2.92)%19.7:clip==3?rest:d,time);
  float hipX=pose[0],hipY=pose[1],chestX=pose[3],chestY=pose[4];
  float stand=pose[43],sit=pose[44];
  var saved=g.Save();
  g.TranslateTransform(pose[9],pose[10]);g.RotateTransform(pose[11]*57.29578f);
  
  g.DrawImage(atlas,new RectangleF(-3,-10,37,21),new RectangleF(1033,651,483,252),GraphicsUnit.Pixel);
  g.Restore(saved);
  Leg(g,0);Leg(g,2);Leg(g,1);
  if(pose[40]<.04f)Leg(g,3);
  Sprite(g,new Rectangle(16,592,492,365),(hipX+chestX)/2-3,(hipY+chestY)/2-1,104-sit*14,68-stand*5+sit*6,pose[2]);
  if(pose[40]>=.04f&&pose[40]<.55f)Leg(g,3);
  Head(g);
  if(pose[40]>=.55f)Leg(g,3);
  return clip==0;
 }
}






