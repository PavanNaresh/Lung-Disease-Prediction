%FINDAFFECTEDAREA.m
% FINDAFFECTEDAREA  Area of lung affected by the predicted disease.
%
%   stats = findAffectedArea(net, img, classIdx)
%   stats = findAffectedArea(net, img, classIdx, 0.5, 0.7)
%
% Inputs
%   net         trained dlnetwork (from trainXrayModel)
%   img         ENHANCED image, HxWx3 uint8 (output of enhanceXray)
%   classIdx    index of the predicted class (not "Normal")
%   threshold   heatmap cutoff 0..1 (default 0.5; lower = larger area)
%   pxSpacingMM (optional) pixel size in mm of the RESIZED image, for mm^2/cm^2
%
% Output fields
%   areaPercent, rightLungPercent, leftLungPercent, zonePercent (upper/middle/lower),
%   region, boundingBox, areaCm2, lungMask, affectedMask, heatmap, overlay
function stats = findAffectedArea(net, img, classIdx, threshold, pxSpacingMM)
if nargin < 4 || isempty(threshold),   threshold = 0.5; end
if nargin < 5, pxSpacingMM = []; end

[H, W, ~] = size(img);

%% 1. Heatmap (Grad-CAM) for the predicted class
% If this errors, run analyzeNetwork(net) and add:
%   gradCAM(net, img, classIdx, FeatureLayer="<last conv/act layer>", ReductionLayer="<softmax/fc layer>")
cam = gradCAM(net, img, classIdx);
cam = mat2gray(imresize(cam, [H W]));

%% 2. Lung mask
lung = segmentLungs(img(:,:,1));

%% 3. Affected region = hot heatmap pixels inside lungs
hot = (cam >= threshold) & lung;
hot = imclose(hot, strel("disk", 5));
hot = bwareaopen(hot, round(0.002 * H * W));    % drop tiny specks
hot = hot & lung;

%% 4. Area numbers
lungPx = nnz(lung);
stats.areaPercent = 100 * nnz(hot) / max(lungPx, 1);

% Per lung (patient's RIGHT lung appears on the image LEFT)
cc = bwconncomp(lung);
rightMask = false(H, W); leftMask = false(H, W);
for k = 1:cc.NumObjects
    m = false(H, W); m(cc.PixelIdxList{k}) = true;
    [~, cx] = find(m); 
    if mean(cx) < W/2, rightMask = rightMask | m; else, leftMask = leftMask | m; end
end
stats.rightLungPercent = 100 * nnz(hot & rightMask) / max(nnz(rightMask), 1);
stats.leftLungPercent  = 100 * nnz(hot & leftMask)  / max(nnz(leftMask), 1);

% Zones: split lung height into thirds
rows = find(any(lung, 2));
r1 = rows(1); r2 = rows(end);
edges = round(linspace(r1, r2, 4));
zoneNames = ["upper", "middle", "lower"];
zonePct = zeros(1, 3);
for z = 1:3
    zm = false(H, W); zm(edges(z):edges(z+1), :) = true;
    zonePct(z) = 100 * nnz(hot & zm & lung) / max(nnz(zm & lung), 1);
end
stats.zonePercent = array2table(zonePct, VariableNames=cellstr(zoneNames));

% Dominant region text
if any(hot(:))
    [rr, cc2] = find(hot);
    side = "Right"; if mean(cc2) >= W/2, side = "Left"; end
    zi = find(mean(rr) <= edges(2:4), 1);
    stats.region = side + " " + zoneNames(zi) + " zone";
    stats.boundingBox = [min(cc2) min(rr) max(cc2)-min(cc2) max(rr)-min(rr)];
else
    stats.region = "Not localized"; stats.boundingBox = [];
end

% Physical area (optional)
if ~isempty(pxSpacingMM)
    stats.areaCm2 = nnz(hot) * pxSpacingMM^2 / 100;
else
    stats.areaCm2 = NaN;
end

%% 5. Outputs for UI / PDF
stats.lungMask     = lung;
stats.affectedMask = hot;
stats.heatmap      = cam;
stats.overlay      = labeloverlay(img, hot, Colormap=[1 0 0], Transparency=0.55);
end

%% ------------------------------------------------------------------------
function lung = segmentLungs(gray)
% Simple lung segmentation: lungs are the dark blobs inside the chest.
g = imgaussfilt(gray, 3);
g = adapthisteq(g);
lung = ~imbinarize(g, graythresh(g));        % dark = lung (+ background)
lung = imclearborder(lung);                  % removes outside background
lung = imopen(lung, strel("disk", 7));
lung = bwareaopen(lung, round(0.01 * numel(gray)));
lung = bwareafilt(lung, 2);                  % two biggest = two lungs
lung = imfill(lung, "holes");
lung = imclose(lung, strel("disk", 15));     % include dense/consolidated parts

% Fallback if segmentation failed
if nnz(lung) < 0.08 * numel(gray)
    [H, W] = size(gray);
    lung = false(H, W);
    lung(round(0.15*H):round(0.9*H), round(0.12*W):round(0.88*W)) = true;
end
end