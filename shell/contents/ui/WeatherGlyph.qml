// SPDX-License-Identifier: GPL-3.0-only
// Lightweight local line icons; independent of the installed icon theme.
import QtQuick
Canvas {
    id:g
    property string sky:""
    property var light:null
    property color ink:"#606060"
    implicitWidth:24;implicitHeight:24
    antialiasing:true
    onSkyChanged:requestPaint()
    onLightChanged:requestPaint()
    onInkChanged:requestPaint()
    onWidthChanged:requestPaint()
    onHeightChanged:requestPaint()
    onPaint:{
        const c=getContext("2d");c.reset();c.save()
        c.scale(width/24,height/24);c.strokeStyle=ink;c.fillStyle=ink;c.lineWidth=1.65;c.lineCap="round";c.lineJoin="round"
        function line(x1,y1,x2,y2){c.beginPath();c.moveTo(x1,y1);c.lineTo(x2,y2);c.stroke()}
        function sun(x,y,r){c.beginPath();c.arc(x,y,r,0,Math.PI*2);c.stroke();for(let i=0;i<8;i++){const a=i*Math.PI/4;line(x+(r+1.6)*Math.cos(a),y+(r+1.6)*Math.sin(a),x+(r+3.1)*Math.cos(a),y+(r+3.1)*Math.sin(a))}}
        function moon(x,y,r){c.beginPath();c.arc(x,y,r,-1.2,3.8);c.quadraticCurveTo(x-1,y-1,x+r*Math.cos(-1.2),y+r*Math.sin(-1.2));c.stroke()}
        function cloud(y){c.beginPath();c.moveTo(5,y+5);c.bezierCurveTo(1,y+5,1,y,5,y-1);c.bezierCurveTo(6,y-6,13,y-8,16,y-2);c.bezierCurveTo(22,y-4,24,y+5,18,y+5);c.lineTo(5,y+5);c.stroke()}
        if(sky==="clear"){if(light===0)moon(12,12,7);else if(light===1)sun(12,12,5);else{c.beginPath();c.arc(12,12,5,0,Math.PI*2);c.stroke()}}
        else if(sky==="partly"){if(light===0)moon(7,7,4.2);else if(light===1)sun(7,7,3);cloud(13)}
        else if(sky==="cloudy")cloud(11)
        else if(sky==="fog"){cloud(8);line(4,17,20,17);line(6,21,18,21)}
        else if(sky==="rain"){cloud(8);for(let x=6;x<=18;x+=6)line(x,16,x-2,21)}
        else if(sky==="snow"){cloud(8);for(let x=6;x<=18;x+=6){line(x-1.6,18,x+1.6,18);line(x,16.3,x,19.7)}}
        else if(sky==="storm"){cloud(7);c.beginPath();c.moveTo(13,13);c.lineTo(9,18);c.lineTo(13,18);c.lineTo(10,23);c.stroke()}
        else line(8,12,16,12)
        c.restore()
    }
}
